#pragma once
#include <stdint.h>
typedef struct {
    char name[32];
    uint64_t received;
    uint64_t sent;
} NFRow;
int nf_read(NFRow *rows, int capacity);
