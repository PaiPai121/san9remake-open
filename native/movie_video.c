#include "movie_video.h"
#include <errno.h>
#include <limits.h>
#include <stdlib.h>
#include <string.h>
#include <libavcodec/avcodec.h>
#include <libavformat/avformat.h>
#include <libavutil/imgutils.h>
#include <libswscale/swscale.h>

struct San9MovieVideo {
    uint8_t *source;
    size_t size, offset;
    AVFormatContext *format;
    AVIOContext *io;
    AVCodecContext *codec;
    AVFrame *frame;
    AVPacket *packet;
    struct SwsContext *colors;
    int stream, flushed, width, height, has_frame;
    uint8_t *rgb;
    int64_t time_us, duration_us;
};

static int read_bytes(void *opaque, uint8_t *target, int requested) {
    San9MovieVideo *m=opaque;
    size_t available=m->size-m->offset;
    if (!available) return AVERROR_EOF;
    size_t count=available<(size_t)requested?available:(size_t)requested;
    memcpy(target,m->source+m->offset,count);m->offset+=count;
    return (int)count;
}

static int64_t seek_bytes(void *opaque, int64_t offset, int whence) {
    San9MovieVideo *m=opaque;
    if (whence==AVSEEK_SIZE) return (int64_t)m->size;
    whence &= ~AVSEEK_FORCE;
    int64_t base=whence==SEEK_SET?0:(whence==SEEK_CUR?(int64_t)m->offset:(whence==SEEK_END?(int64_t)m->size:-1));
    if (base<0 || offset < -base || offset>(int64_t)m->size-base) return AVERROR(EINVAL);
    m->offset=(size_t)(base+offset);
    return (int64_t)m->offset;
}

void san9_movie_video_close(San9MovieVideo *m) {
    if (!m) return;
    sws_freeContext(m->colors);
    av_packet_free(&m->packet);av_frame_free(&m->frame);
    avcodec_free_context(&m->codec);avformat_close_input(&m->format);
    if (m->io) av_freep(&m->io->buffer);
    avio_context_free(&m->io);
    free(m->rgb);free(m->source);free(m);
}

San9MovieVideo *san9_movie_video_open(const uint8_t *source, size_t size) {
    if (!source || !size || size>INT64_MAX) return NULL;
    San9MovieVideo *m=calloc(1,sizeof(*m));
    if (!m) return NULL;
    m->source=malloc(size);m->size=size;
    if (!m->source) goto failed;
    memcpy(m->source,source,size);
    uint8_t *buffer=av_malloc(32768);
    if (!buffer) goto failed;
    m->io=avio_alloc_context(buffer,32768,0,m,read_bytes,NULL,seek_bytes);
    if (!m->io) {av_free(buffer);goto failed;}
    m->format=avformat_alloc_context();
    if (!m->format) goto failed;
    m->format->pb=m->io;m->format->flags|=AVFMT_FLAG_CUSTOM_IO;
    if (avformat_open_input(&m->format,NULL,NULL,NULL)<0 || avformat_find_stream_info(m->format,NULL)<0) goto failed;
    const AVCodec *decoder=NULL;
    m->stream=av_find_best_stream(m->format,AVMEDIA_TYPE_VIDEO,-1,-1,&decoder,0);
    if (m->stream<0) goto failed;
    m->codec=avcodec_alloc_context3(decoder);
    if (!m->codec || avcodec_parameters_to_context(m->codec,m->format->streams[m->stream]->codecpar)<0) goto failed;
    m->codec->thread_count=1;
    if (avcodec_open2(m->codec,decoder,NULL)<0) goto failed;
    m->frame=av_frame_alloc();m->packet=av_packet_alloc();
    if (!m->frame || !m->packet) goto failed;
    m->width=m->codec->width;m->height=m->codec->height;
    if (m->width<=0 || m->height<=0 || av_image_check_size(m->width,m->height,0,NULL)<0) goto failed;
    m->rgb=malloc((size_t)m->width*m->height*3);
    if (!m->rgb) goto failed;
    m->duration_us=m->format->duration;
    return m;
failed:
    san9_movie_video_close(m);return NULL;
}

int san9_movie_video_next(San9MovieVideo *m) {
    if (!m) return AVERROR(EINVAL);
    for (;;) {
        int status=avcodec_receive_frame(m->codec,m->frame);
        if (status>=0) {
            if (m->frame->width!=m->width || m->frame->height!=m->height) return AVERROR_INVALIDDATA;
            m->colors=sws_getCachedContext(m->colors,m->width,m->height,m->frame->format,
                m->width,m->height,AV_PIX_FMT_RGB24,SWS_BICUBIC,NULL,NULL,NULL);
            if (!m->colors) return AVERROR(ENOMEM);
            uint8_t *planes[]={m->rgb,NULL,NULL,NULL};int strides[]={m->width*3,0,0,0};
            if (sws_scale(m->colors,(const uint8_t *const *)m->frame->data,m->frame->linesize,0,m->height,planes,strides)!=m->height) return AVERROR_INVALIDDATA;
            int64_t timestamp=m->frame->best_effort_timestamp;
            if (timestamp==AV_NOPTS_VALUE) return AVERROR_INVALIDDATA;
            m->time_us=av_rescale_q(timestamp,m->format->streams[m->stream]->time_base,AV_TIME_BASE_Q);
            m->has_frame=1;av_frame_unref(m->frame);return 1;
        }
        if (status==AVERROR_EOF) return 0;
        if (status!=AVERROR(EAGAIN)) return status;
        if (m->flushed) return AVERROR_INVALIDDATA;
        do {
            status=av_read_frame(m->format,m->packet);
            if (status<0) break;
            if (m->packet->stream_index==m->stream) break;
            av_packet_unref(m->packet);
        } while (1);
        if (status==AVERROR_EOF) {status=avcodec_send_packet(m->codec,NULL);m->flushed=1;}
        else if (status>=0) status=avcodec_send_packet(m->codec,m->packet);
        av_packet_unref(m->packet);
        if (status<0) return status;
    }
}

const uint8_t *san9_movie_video_rgb(const San9MovieVideo *m) {return m&&m->has_frame?m->rgb:NULL;}
int san9_movie_video_width(const San9MovieVideo *m) {return m?m->width:0;}
int san9_movie_video_height(const San9MovieVideo *m) {return m?m->height:0;}
int64_t san9_movie_video_time_us(const San9MovieVideo *m) {return m?m->time_us:0;}
int64_t san9_movie_video_duration_us(const San9MovieVideo *m) {return m?m->duration_us:0;}
