/* CPU storage execution ABI for fused postfix expressions and strided matmul.
 * Descriptor offsets are measured in float elements, not bytes. */
#include <stdint.h>
void mt_fuse_slots(float *,const float *const *,int64_t,int64_t,const int64_t *,const int64_t *,int64_t,float *);
void mt_matmul13(float *,const float *,const float *,int64_t,int64_t,int64_t,int64_t,int64_t,int64_t,int64_t);
// Repeated [op, out, left, right, rank, K or axis, dims..., left strides..., right strides...].
// Ops 3 and 4 consume a second multiply record with the same shape and output.
void mt_training_matmul_group(float *const *, const int64_t *, int64_t);
void mt_batch_matmul(float *,const float *,const float *,int64_t,int64_t,int64_t,const int64_t *,const int64_t *,const int64_t *);
int64_t mt_embedding(float *,const float *,const float *,int64_t,int64_t,int64_t,int64_t,int64_t,int64_t,int64_t);
int mt_storage_gemm4_available(int64_t m,int64_t k);
int64_t mt_all_finite(const float *, int64_t);
void mt_moment(float *,int64_t,const float *,const float *,const float *,const float *,int64_t,int64_t,int64_t,int64_t);
void mt_adaptive(float *,int64_t,const float *,const float *,const float *,const float *,const float *,const float *,const float *,const float *,const float *);
void mt_adam_step(float *, float *, float *, const float *, const float *, const float *,
                  const float *, const float *, const float *, int64_t, int64_t, int64_t, int64_t,
                  float, float, float, float, float, float, float);
int64_t mt_training_shape(int64_t batch, int64_t width);
int64_t mt_training_batch(void);
int64_t mt_training_width(void);
int64_t mt_training_mlp_enabled(void);
void mt_training_silu(float *, const float *, float *, float *);
void mt_training_mlp(const float *x, const float *w1, const float *b1,
                     const float *w2, const float *b2, float *hidden,
                     float *projection, float *exponential, float *denominator, float *logits);
int64_t mt_training_backward_enabled(void);
void mt_training_backward(const float *x, const float *w2, const float *target,
                          const float *e, const float *den, float *hidden, float *logits,
                          float *rows, float *loss, float *dw1, float *db1, float *dw2, float *db2);
int64_t mt_training_optimizer_enabled(void);
int64_t mt_training_optimizer(float *const *, float, float, float, float, float);
int64_t mt_training_single_enabled(void);
int64_t mt_training_step(float *const *, float, float, float, float, float);
