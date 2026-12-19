#include <stdint.h>
#include <time.h>

int64_t selune_coord_unix_epoch_sec(void) {
  time_t now = time(NULL);
  if (now < 0) {
    return -1;
  }
  return (int64_t)now;
}
