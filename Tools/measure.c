// Usage: measure seconds pid [pid ...]. One logical core = 100%.
#include <libproc.h>
#include <mach/mach_time.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/resource.h>
#include <unistd.h>
int main(int argc, char **argv) {
  if (argc < 3)
    return 1;
  mach_timebase_info_data_t tb;
  mach_timebase_info(&tb);
  double factor = (double)tb.numer / tb.denom;
  int seconds = atoi(argv[1]);
  struct rusage_info_v2 first[argc], now;
  uint64_t start = mach_absolute_time();
  for (int i = 2; i < argc; i++)
    if (proc_pid_rusage(atoi(argv[i]), RUSAGE_INFO_V2,
                        (rusage_info_t *)&first[i]))
      return 2;
  sleep(seconds);
  double elapsed = mach_absolute_time() - start;
  for (int i = 2; i < argc; i++) {
    if (proc_pid_rusage(atoi(argv[i]), RUSAGE_INFO_V2, (rusage_info_t *)&now))
      return 3;
    printf("pid %s: %.3f%% CPU, %.2f idle wakeups/s, %.1f MiB footprint\n",
           argv[i],
           100.0 *
               (now.ri_user_time + now.ri_system_time - first[i].ri_user_time -
                first[i].ri_system_time) /
               elapsed,
           (now.ri_pkg_idle_wkups - first[i].ri_pkg_idle_wkups) * 1e9 /
               (elapsed * factor),
           now.ri_phys_footprint / 1048576.0);
  }
}
