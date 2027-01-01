/* Exact integer ports of the supplied San9PK/KOEIGrpX pixel paths.
 * Source identities and instruction boundaries: docs/original-rendering-evidence.md.
 * No generated art, floating alpha, color correction, or altered layer order.
 */
#include "pixel_kernels.h"
#include <stdlib.h>

static int min(int a,int b){return a<b?a:b;}
static int max(int a,int b){return a>b?a:b;}
static uint32_t u32(const uint8_t *p){return (uint32_t)p[0]|(uint32_t)p[1]<<8|(uint32_t)p[2]<<16|(uint32_t)p[3]<<24;}
static uint16_t pack(int r,int g,int b){return ((min(r,255)&248)<<7)|((min(g,255)&248)<<2)|((min(b,255)>>3)&31);}
static uint16_t opaque(uint32_t q){return pack(q&255,q>>8&255,q>>16&255);}
static uint16_t blend(uint32_t q,uint16_t d,uint32_t key,int mode,int amount,uint32_t packed){
    if(mode!=0&&mode!=10&&mode!=11&&mode!=12&&mode!=13&&q==key)return d;
    int r=q&255,g=q>>8&255,b=q>>16&255,a=q>>24;
    int dr=d>>7&248,dg=d>>2&248,db=d<<3&248;
    switch(mode){
        case 0:case 1:case 12:return opaque(q);
        case 2:
            if(a==0)return d;
            r&=248;g&=248;b&=248;
            if(!(a&128)){
                r=(r*a+dr*(127-a))>>7;g=(g*a+dg*(127-a))>>7;b=(b*a+db*(127-a))>>7;
                a=a*a>>7;
            }
            return pack(r,g,b)|((a&1)<<15);
        case 3:return pack((r*a+dr*(128-a))/128,(g*a+dg*(128-a))/128,(b*a+db*(128-a))/128);
        case 13:{
            int rr=(r*a+dr*(128-a))/128,gg=(g*a+dg*(128-a))/128,bb=(b*a+db*(128-a))/128;
            return ((rr&248)<<7)|((gg&248)<<2)|((bb&255)>>3);
        }
        case 4:return pack(dr+((r&248)*amount>>8),dg+((g&248)*amount>>8),db+((b&248)*amount>>8));
        case 5:r=r*amount/256;return pack(dr+r,dg+r,db+r);
        /* EXE5C0F80: temporary DIB adds raw independent RGB lanes.
         * Its transparent key is the source index, checked in san9_blit.
         * This is distinct from both DLL additive branches above. */
        case 10:return pack(dr+r*amount/256,dg+g*amount/256,db+b*amount/256);
        /* EXE5C0D00: mode4 with amount>=256 falls through to this
         * /255 interpolation at amount255, with a lower lane bound8. */
        case 11:return pack(max(8,(r*amount+dr*(255-amount))/255),
            max(8,(g*amount+dg*(255-amount))/255),max(8,(b*amount+db*(255-amount))/255));
        case 8:case 9:{
            int mask=mode==8?248:255;
            return pack(((r&mask)*amount+dr*(255-amount))>>8,
                ((g&mask)*amount+dg*(255-amount))>>8,
                ((b&mask)*amount+db*(255-amount))>>8);
        }
        case 6:case 7:{
            uint32_t e=packed>>8;
            int cr=(e&31)<<3,cg=(e>>5&31)<<3,cb=(e>>10&31)<<3;
            int opacity=e>>16&240,tint=e>>12&240,mask=mode==6?248:255;
            r=((r&mask)*(255-tint)+cr*tint)>>8;
            g=((g&mask)*(255-tint)+cg*tint)>>8;
            b=((b&mask)*(255-tint)+cb*tint)>>8;
            return pack((r*opacity+dr*(255-opacity))>>8,(g*opacity+dg*(255-opacity))>>8,(b*opacity+db*(255-opacity))>>8);
        }
    }
    return d;
}
static uint16_t mask_blend(uint32_t q,uint16_t d,int weight){
    int source=256-weight;
    return pack(((q&255)*source+(d>>7&248)*weight)>>8,
        ((q>>8&255)*source+(d>>2&248)*weight)>>8,
        ((q>>16&255)*source+(d<<3&248)*weight)>>8);
}
int san9_resize(San9Pixels *s,San9Point size){
    if(size.x<0||size.y<0||(size_t)size.x*size.y>SIZE_MAX/sizeof(uint16_t))return 0;
    size_t count=(size_t)size.x*size.y;
    uint16_t *words=count?calloc(count,sizeof(uint16_t)):NULL;
    if(count&&!words)return 0;
    free(s->words);s->words=words;s->width=size.x;s->height=size.y;return 1;
}
void san9_fill(San9Pixels *s,uint16_t word){for(size_t i=0;i<(size_t)s->width*s->height;i++)s->words[i]=word;}
int san9_copy555(San9Pixels *s,San9Bytes source,int stride,San9Point size,San9Point destination){
    if(size.x<0||size.y<0||stride<size.x*2||(size.y&&(size_t)stride*(size.y-1)+(size_t)size.x*2>source.size))return 0;
    int x0=max(0,destination.x),x1=min(s->width,destination.x+size.x);
    int y0=max(0,destination.y),y1=min(s->height,destination.y+size.y);
    if(x0>=x1||y0>=y1)return 1;
    for(int y=y0;y<y1;y++){
        const uint8_t *in=source.data+(size_t)(y-destination.y)*stride+(x0-destination.x)*2;
        uint16_t *out=s->words+(size_t)y*s->width+x0;
        for(int x=x0;x<x1;x++,in+=2,out++){
            uint16_t word=(in[0]|(uint16_t)in[1]<<8)&0x7fff;
            if(word)*out=word;
        }
    }
    return 1;
}
static int palette_valid(San9Bytes quads){return quads.size>=4&&quads.size%4==0;}
int san9_unit_occlusion(San9Pixels *s,San9Bytes indices,int stride,San9Point size,
    San9Bytes quads,San9Point destination,int amount,int mmx){
    if(size.x<0||size.y<0||stride<size.x||(size.y&&(size_t)stride*(size.y-1)+size.x>indices.size)||!palette_valid(quads)||amount<0||amount>255)return 0;
    int x0=max(0,destination.x),x1=min(s->width,destination.x+size.x);
    int y0=max(0,destination.y),y1=min(s->height,destination.y+size.y);
    if(x0>=x1||y0>=y1)return 1;
    uint32_t key=u32(quads.data);int key_flags[256];size_t count=quads.size/4;
    if(count>256)return 0;
    for(size_t i=0;i<count;i++)key_flags[i]=u32(quads.data+i*4)==key;
    for(int y=y1-1;y>=y0;y--){
        size_t row=(size_t)(y-destination.y)*stride;
        for(int x=x0;x<x1;x++){
            int sx=x-destination.x,index=indices.data[row+sx];if((size_t)index>=count)return 0;
            int is_key=key_flags[index],tx=x,ty=y;
            int left=x>x0&&key_flags[indices.data[row+sx-1]]!=is_key;
            int below=y<y1-1&&key_flags[indices.data[row+stride+sx]]!=is_key;
            if(!left&&!below)continue;
            /* The source scalar routine targets the neighbor even when the
             * current source is key. The MMX routine targets the current key.
             * Keep that real DLL difference rather than repairing its contour.
             */
            if(!mmx||!is_key){if(left)tx--;else ty++;}
            uint16_t *out=s->words+(size_t)ty*s->width+tx,d=*out;
            int background=(mmx?255:256)-amount;
            *out=pack((160*amount+(d>>7&248)*background)>>8,
                (248*amount+(d>>2&248)*background)>>8,
                (248*amount+(d<<3&248)*background)>>8);
        }
    }
    return 1;
}
int san9_blit(San9Pixels *s,San9Bytes indices,int stride,San9Point size,San9Bytes quads,
    San9Point destination,int mode,int key_index,int bottom_up,int amount,uint32_t packed){
    if(size.x<0||size.y<0||stride<size.x||(size.y&&(size_t)stride*(size.y-1)+size.x>indices.size)||!palette_valid(quads)||key_index< -1||(key_index>=0&&(size_t)key_index>=quads.size/4)||mode<0||mode>13)return 0;
    uint32_t colors[256];size_t count=quads.size/4;if(count>256)return 0;
    for(size_t i=0;i<count;i++)colors[i]=u32(quads.data+i*4);
    uint32_t key=key_index<0?UINT32_MAX:colors[key_index];
    int x0=max(0,destination.x),x1=min(s->width,destination.x+size.x);
    int y0=max(0,destination.y),y1=min(s->height,destination.y+size.y);
    if(x0>=x1||y0>=y1)return 1;
    for(int y=y0;y<y1;y++){
        int sy=y-destination.y;if(bottom_up)sy=size.y-1-sy;
        const uint8_t *source=indices.data+(size_t)sy*stride+x0-destination.x;
        uint16_t *target=s->words+(size_t)y*s->width+x0;
        for(int x=x0;x<x1;x++,source++,target++){
            if(*source>=count)return 0;
            if((mode==10||mode==11||mode==12||mode==13)&&*source==key_index)continue;
            *target=blend(colors[*source],*target,key,mode,amount,packed);
        }
    }
    return 1;
}
int san9_mask(San9Pixels *s,San9Bytes indices,int stride,San9Bytes mask,int mask_stride,
    San9Point size,San9Bytes quads,San9Bytes mask_quads,San9Point destination,int bottom_up){
    if(size.x<0||size.y<0||stride<size.x||mask_stride<size.x||(size_t)stride*size.y>indices.size||(size_t)mask_stride*size.y>mask.size||!palette_valid(quads)||!palette_valid(mask_quads))return 0;
    int x0=max(0,destination.x),x1=min(s->width,destination.x+size.x);
    int y0=max(0,destination.y),y1=min(s->height,destination.y+size.y);
    if(x0>=x1||y0>=y1)return 1;
    for(int y=y0;y<y1;y++){
        int sy=y-destination.y;if(bottom_up)sy=size.y-1-sy;
        size_t source=(size_t)sy*stride+x0-destination.x,mi=(size_t)sy*mask_stride+x0-destination.x;
        uint16_t *target=s->words+(size_t)y*s->width+x0;
        for(int x=x0;x<x1;x++,source++,mi++,target++){
            int index=mask.data[mi];if(!index)continue;
            size_t color=(size_t)indices.data[source]*4,weight=(size_t)index*4;
            if(color+4>quads.size||weight+4>mask_quads.size)return 0;
            *target=mask_blend(u32(quads.data+color),*target,mask_quads.data[weight]);
        }
    }
    return 1;
}
int san9_land(San9Pixels *s,San9Bytes indices,int stride,int period_x,int period_y,
    San9Bytes mask,int mask_stride,San9Bytes quads,San9Bytes mask_quads,San9Rect area,
    San9Point delta,San9Point world,San9Point output,int base){
    if(period_x<=0||period_y<=0||stride<period_x+64||mask_stride<delta.x+area.width||delta.x<0||delta.y<0||world.x<0||world.y<0||area.width<0||area.height<0||area.x+output.x<0||area.y+output.y<0||area.x+output.x+area.width>s->width||area.y+output.y+area.height>s->height||(size_t)stride*period_y>indices.size||(size_t)mask_stride*(delta.y+area.height)>mask.size||!palette_valid(quads)||!palette_valid(mask_quads))return 0;
    uint32_t key=u32(quads.data);
    for(int row=0;row<area.height;row++){
        const uint8_t *m=mask.data+(size_t)(delta.y+row)*mask_stride+delta.x;
        int left=0,right=area.width;
        if(base){while(left<right&&!m[left])left++;while(right>left&&!m[right-1])right--;}
        if(left==right)continue;
        int sx=(world.x+(base?left:0))%period_x,sy=(world.y+row)%period_y;
        const uint8_t *source=indices.data+(size_t)sy*stride+sx;
        uint16_t *target=s->words+(size_t)(area.y+row+output.y)*s->width+area.x+left+output.x;
        for(int column=left;column<right;column++,source++,target++){
            int mask_index=m[column];if(!base&&!mask_index)continue;
            size_t at=(size_t)*source*4,weight=(size_t)mask_index*4;
            if(at+4>quads.size||(!base&&weight+4>mask_quads.size))return 0;
            uint32_t q=u32(quads.data+at);
            *target=base?(q==key?*target:opaque(q)):mask_blend(q,*target,mask_quads.data[weight]);
        }
    }
    return 1;
}
