#include "Reader.h"
#include <stdio.h>
#include <string.h>
#include <unistd.h>

// Read-only subset of the c2pa-c-ffi ABI shipped with c2pa-python 0.39.1.
extern void *c2pa_settings_new(void);
extern int c2pa_settings_update_from_string(void *, const char *, const char *);
extern void *c2pa_context_builder_new(void);
extern int c2pa_context_builder_set_settings(void *, void *);
extern void *c2pa_context_builder_build(void *);
extern void *c2pa_reader_from_context(void *);
extern void *c2pa_reader_with_stream(void *, const char *, void *);
extern char *c2pa_reader_json(void *);
extern void *c2pa_create_stream(void *, ssize_t (*)(void *, uint8_t *, ssize_t),
    ssize_t (*)(void *, ssize_t, int), ssize_t (*)(void *, const uint8_t *, ssize_t),
    ssize_t (*)(void *));
extern void c2pa_release_stream(void *);

typedef struct { const uint8_t *data; ssize_t size, pos; } Input;
static ssize_t readBytes(void *ctx, uint8_t *out, ssize_t n) {
    Input *s = ctx;
    if (n < 0) return -1;
    if (s->pos >= s->size) return 0;
    if (n > s->size - s->pos) n = s->size - s->pos;
    if (n) memcpy(out, s->data + s->pos, n);
    s->pos += n;
    return n;
}
static ssize_t seekBytes(void *ctx, ssize_t offset, int mode) {
    Input *s = ctx;
    ssize_t start = (mode == SEEK_END ? s->size : mode == SEEK_CUR ? s->pos : 0), pos;
    if (__builtin_add_overflow(start, offset, &pos) || pos < 0) return -1;
    return s->pos = pos;
}
static ssize_t noWrite(void *ctx, const uint8_t *p, ssize_t n) { return -1; }
static ssize_t flushBytes(void *ctx) { return 0; }

char *read_report(const uint8_t *bytes, size_t count, const char *mime) {
    Input in = {bytes, (ssize_t)count, 0};
    void *builder = NULL, *context = NULL, *reader = NULL, *stream = NULL;
    void *settings = c2pa_settings_new();
    char *result = NULL;
    if (!settings || c2pa_settings_update_from_string(settings,
        "{\"verify\":{\"remote_manifest_fetch\":false,\"ocsp_fetch\":false,\"verify_after_reading\":true}}", "json")) goto done;
    builder = c2pa_context_builder_new();
    if (!builder || c2pa_context_builder_set_settings(builder, settings)) goto done;
    context = c2pa_context_builder_build(builder);
    builder = NULL; // build and with_stream consume their first argument
    if (!context) goto done;
    stream = c2pa_create_stream(&in, readBytes, seekBytes, noWrite, flushBytes);
    if (!stream) goto done;
    reader = c2pa_reader_from_context(context);
    if (!reader) goto done;
    reader = c2pa_reader_with_stream(reader, mime, stream);
    if (reader) result = c2pa_reader_json(reader);
done:
    if (reader) c2pa_free(reader);
    if (stream) c2pa_release_stream(stream);
    if (context) c2pa_free(context);
    if (builder) c2pa_free(builder);
    if (settings) c2pa_free(settings);
    return result;
}
