#include <stdint.h>
#include <stddef.h>
// Returns the SDK's UTF-8 manifest report. The caller must release it.
char *read_report(const uint8_t *bytes, size_t count, const char *mime);
int c2pa_free(void *);
