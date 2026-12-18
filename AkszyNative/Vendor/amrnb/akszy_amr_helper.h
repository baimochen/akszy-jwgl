#ifndef AKSZY_AMR_HELPER_H
#define AKSZY_AMR_HELPER_H
#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
int akszy_encode_amrnb(const int16_t *pcm_samples, size_t sample_count, uint8_t *out_buf, size_t out_cap);
#ifdef __cplusplus
}
#endif
#endif
