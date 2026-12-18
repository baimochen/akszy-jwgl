#include "akszy_amr_helper.h"
#include "interf_dec.h"
#include "interf_enc.h"
#include <stdlib.h>
#include <string.h>
#include <vector>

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

static size_t amrnb_frame_size_from_toc(uint8_t toc) {
    static const size_t kFrameSizes[16] = {
        13, 14, 16, 18, 20, 21, 27, 32,
        6,  1,  1,  1,  1,  1,  1,  1
    };
    return kFrameSizes[(toc >> 3) & 0x0F];
}

int akszy_decode_amrnb_alloc(const uint8_t *amr_data, size_t amr_len, int16_t **out_samples, size_t *out_sample_count) {
    if (!amr_data || amr_len < 7 || !out_samples || !out_sample_count) return -1;
    if (memcmp(amr_data, "#!AMR\n", 6) != 0) return -1;

    void *dec = Decoder_Interface_init();
    if (!dec) return -1;

    std::vector<int16_t> pcm;
    pcm.reserve((amr_len / 13 + 1) * 160);
    int16_t frame_pcm[160];

    size_t pos = 6;
    while (pos < amr_len) {
        size_t fsz = amrnb_frame_size_from_toc(amr_data[pos]);
        if (fsz == 0 || pos + fsz > amr_len) break;
        Decoder_Interface_Decode(dec, amr_data + pos, frame_pcm, 0);
        pcm.insert(pcm.end(), frame_pcm, frame_pcm + 160);
        pos += fsz;
    }

    Decoder_Interface_exit(dec);
    if (pcm.empty()) return -1;

    size_t byte_len = pcm.size() * sizeof(int16_t);
    int16_t *buf = (int16_t *)malloc(byte_len);
    if (!buf) return -1;
    memcpy(buf, pcm.data(), byte_len);
    *out_samples = buf;
    *out_sample_count = pcm.size();
    return 0;
}

void akszy_free_buffer(void *ptr) {
    free(ptr);
}
