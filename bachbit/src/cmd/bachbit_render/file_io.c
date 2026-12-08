#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <string.h>
#include "moonbit.h"

int32_t walzer_write_bytes(moonbit_bytes_t path_utf8, moonbit_bytes_t data) {
  int32_t plen = Moonbit_array_length(path_utf8);
  int32_t dlen = Moonbit_array_length(data);
  if (plen <= 0 || plen >= 4096) {
    return -1;
  }
  char path[4096];
  memcpy(path, (const void *)path_utf8, (size_t)plen);
  path[plen] = '\0';
  FILE *fp = fopen(path, "wb");
  if (!fp) {
    return -2;
  }
  size_t wrote = 0;
  if (dlen > 0) {
    wrote = fwrite((const void *)data, 1, (size_t)dlen, fp);
  }
  int rc = fclose(fp);
  if ((int32_t)wrote != dlen || rc != 0) {
    return -3;
  }
  return 0;
}

moonbit_bytes_t walzer_read_bytes(moonbit_bytes_t path_utf8) {
  int32_t plen = Moonbit_array_length(path_utf8);
  if (plen <= 0 || plen >= 4096) {
    return moonbit_make_bytes(0, 0);
  }
  char path[4096];
  memcpy(path, (const void *)path_utf8, (size_t)plen);
  path[plen] = '\0';
  FILE *fp = fopen(path, "rb");
  if (!fp) {
    return moonbit_make_bytes(0, 0);
  }
  if (fseek(fp, 0, SEEK_END) != 0) {
    fclose(fp);
    return moonbit_make_bytes(0, 0);
  }
  long sz = ftell(fp);
  if (sz <= 0 || sz > 16 * 1024 * 1024) {
    fclose(fp);
    return moonbit_make_bytes(0, 0);
  }
  rewind(fp);
  moonbit_bytes_t out = moonbit_make_bytes((int32_t)sz, 0);
  size_t nread = fread((void *)out, 1, (size_t)sz, fp);
  fclose(fp);
  if ((long)nread != sz) {
    return moonbit_make_bytes(0, 0);
  }
  return out;
}
