#pragma once
#include <stddef.h>
#include <stdint.h>

typedef struct { const uint8_t *data; size_t size; } San9Bytes;
typedef struct { int32_t x, y; } San9Point;
typedef struct { int32_t x, y, width, height; } San9Rect;
typedef struct { uint16_t *words; int32_t width, height; } San9Pixels;

int san9_resize(San9Pixels *surface, San9Point size);
void san9_fill(San9Pixels *surface, uint16_t word);
int san9_copy555(San9Pixels *surface, San9Bytes source, int stride_bytes,
    San9Point size, San9Point destination);
int san9_unit_occlusion(San9Pixels *surface, San9Bytes indices, int stride,
    San9Point size, San9Bytes quads, San9Point destination, int amount, int mmx);
int san9_blit(San9Pixels *surface, San9Bytes indices, int stride, San9Point size,
    San9Bytes quads, San9Point destination, int mode, int key_index,
    int bottom_up, int amount, uint32_t packed_mode);
int san9_mask(San9Pixels *surface, San9Bytes indices, int stride, San9Bytes mask,
    int mask_stride, San9Point size, San9Bytes quads, San9Bytes mask_quads,
    San9Point destination, int bottom_up);
int san9_land(San9Pixels *surface, San9Bytes indices, int stride, int period_x,
    int period_y, San9Bytes mask, int mask_stride, San9Bytes quads,
    San9Bytes mask_quads, San9Rect area, San9Point source_delta,
    San9Point world_start, San9Point output_offset, int base);
