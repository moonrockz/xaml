#include <moonbit.h>

/* The number of markers that exist. */
static int32_t markers = 0;

static void free_marker(void *marker) {
  (void)marker;
  markers--;
}

MOONBIT_EXPORT void *probe_new_marker(void) {
  markers++;
  return moonbit_make_external_object(free_marker, 0);
}

MOONBIT_EXPORT int32_t probe_markers(void) { return markers; }
