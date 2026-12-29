#include <stdbool.h>
#include <stdint.h>

typedef struct {
  uint32_t busy, idle;
  uint64_t used, received, sent;
  int pressure, level;
} Totals;
typedef struct {
  int pid;
  uint64_t started, cpu, footprint;
} TaskSample;
Totals totals(void);
int tasks(TaskSample *out, int capacity);
