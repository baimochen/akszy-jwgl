#include "akszy_amr_helper.h"
#include "interf_enc.h"
#include <string.h>

int akszy_encode_amrnb(const int16_t *pcm_samples, size_t sample_count, uint8_t *out_buf, size_t out_cap) {
    if (!pcm_samples || !out_buf || out_cap < 6) return -1;
    void *enc = Encoder_Interface_init(0);
    if (!enc) return -1;

    memcpy(out_buf, "#!AMR\n", 6);
    size_t pos = 6;
    int16_t frame[160];
    uint8_t enc_frame[64];

    for (size_t offset = 0; offset < sample_count; offset += 160) {
        size_t remain = sample_count - offset;
        if (remain >= 160) {
            memcpy(frame, pcm_samples + offset, 160 * sizeof(int16_t));
        } else {
            memset(frame, 0, sizeof(frame));
            memcpy(frame, pcm_samples + offset, remain * sizeof(int16_t));
        }
        int n = Encoder_Interface_Encode(enc, MR122, frame, enc_frame, 0);
        if (n <= 0 || pos + (size_t)n > out_cap) {
            Encoder_Interface_exit(enc);
            return -1;
        }
        memcpy(out_buf + pos, enc_frame, (size_t)n);
        pos += (size_t)n;
    }

    Encoder_Interface_exit(enc);
    return (int)pos;
}
