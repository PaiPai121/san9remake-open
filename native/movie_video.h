#ifndef SAN9_MOVIE_VIDEO_H
#define SAN9_MOVIE_VIDEO_H
#include <stddef.h>
#include <stdint.h>

/* Decode the supplied compressed video, one frame at a time. Audio is a
 * separate stream/clock consumer; this interface never substitutes silence. */
typedef struct San9MovieVideo San9MovieVideo;
San9MovieVideo *san9_movie_video_open(const uint8_t *source, size_t size);
void san9_movie_video_close(San9MovieVideo *movie);
/* 1=frame, 0=complete, negative=FFmpeg error. Frame remains owned by movie. */
int san9_movie_video_next(San9MovieVideo *movie);
const uint8_t *san9_movie_video_rgb(const San9MovieVideo *movie);
int san9_movie_video_width(const San9MovieVideo *movie);
int san9_movie_video_height(const San9MovieVideo *movie);
int64_t san9_movie_video_time_us(const San9MovieVideo *movie);
int64_t san9_movie_video_duration_us(const San9MovieVideo *movie);
#endif
