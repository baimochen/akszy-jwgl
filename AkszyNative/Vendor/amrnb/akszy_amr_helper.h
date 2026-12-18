#ifndef AKSZY_AMR_HELPER_H
#define AKSZY_AMR_HELPER_H
#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
int akszy_encode_amrnb(const int16_t *pcm_samples, size_t sample_count, uint8_t *out_buf, size_t out_cap);
int akszy_decode_amrnb_alloc(const uint8_t *amr_data, size_t amr_len, int16_t **out_samples, size_t *out_sample_count);
void akszy_free_buffer(void *ptr);
#ifdef __cplusplus
}
#endif
#endif
