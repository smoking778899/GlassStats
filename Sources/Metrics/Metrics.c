#include "Metrics.h"
#include <libproc.h>
#include <mach/mach.h>
#include <net/if.h>
#include <net/if_dl.h>
#include <net/route.h>
#include <stdlib.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/sysctl.h>

// Called on one serial queue. Keep the host port and routing buffer across
// ticks.
Totals totals(void) {
  static mach_port_t host;
  if (!host)
    host = mach_host_self();
  Totals t = {.pressure = -1};
  host_cpu_load_info_data_t load;
  mach_msg_type_number_t n = HOST_CPU_LOAD_INFO_COUNT;
  if (host_statistics(host, HOST_CPU_LOAD_INFO, (host_info_t)&load, &n) ==
      KERN_SUCCESS) {
    t.busy = load.cpu_ticks[CPU_STATE_USER] + load.cpu_ticks[CPU_STATE_SYSTEM] +
             load.cpu_ticks[CPU_STATE_NICE];
    t.idle = load.cpu_ticks[CPU_STATE_IDLE];
  }
  // Stats Modules/RAM/readers.swift: exclude purgeable and file-backed pages.
  vm_statistics64_data_t v;
  n = HOST_VM_INFO64_COUNT;
  if (host_statistics64(host, HOST_VM_INFO64, (host_info64_t)&v, &n) ==
      KERN_SUCCESS) {
    int64_t pages = (int64_t)v.active_count + v.inactive_count +
                    v.speculative_count + v.wire_count +
                    v.compressor_page_count - v.purgeable_count -
                    v.external_page_count;
    if (pages > 0)
      t.used = pages * vm_page_size;
  }
  int available;
  size_t size = sizeof(available);
  if (!sysctlbyname("kern.memorystatus_level", &available, &size, NULL, 0) &&
      available >= 0 && available <= 100)
    t.pressure = 100 - available;
  size = sizeof(t.level);
  sysctlbyname("kern.memorystatus_vm_pressure_level", &t.level, &size, NULL, 0);

  // 64-bit link counters. Count physical en* interfaces once, excluding VPN
  // duplicates.
  int mib[] = {CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0};
  static char *buffer;
  static size_t capacity;
  size = capacity;
  if (!buffer || sysctl(mib, 6, buffer, &size, NULL, 0)) {
    if (sysctl(mib, 6, NULL, &size, NULL, 0))
      return t;
    size += 4096;
    char *next = realloc(buffer, size);
    if (!next)
      return t;
    buffer = next;
    capacity = size;
    if (sysctl(mib, 6, buffer, &size, NULL, 0))
      return t;
  }
  for (size_t pos = 0; pos + sizeof(struct if_msghdr2) <= size;) {
    struct if_msghdr2 *m = (void *)(buffer + pos);
    if (!m->ifm_msglen || pos + m->ifm_msglen > size)
      break;
    pos += m->ifm_msglen;
    if (m->ifm_type != RTM_IFINFO2 ||
        m->ifm_msglen < sizeof(*m) + sizeof(struct sockaddr_dl))
      continue;
    struct sockaddr_dl *s = (void *)(m + 1);
    if (s->sdl_nlen >= 3 && !memcmp(s->sdl_data, "en", 2)) {
      t.received += m->ifm_data.ifi_ibytes;
      t.sent += m->ifm_data.ifi_obytes;
    }
  }
  return t;
}

int tasks(TaskSample *out, int capacity) {
  int *ids = calloc(capacity, sizeof(int));
  if (!ids)
    return 0;
  int count = proc_listallpids(ids, capacity * sizeof(int)), written = 0;
  for (int i = 0; i < count && i < capacity; i++) {
    struct rusage_info_v2 r;
    if (ids[i] > 0 &&
        !proc_pid_rusage(ids[i], RUSAGE_INFO_V2, (rusage_info_t *)&r)) {
      out[written++] =
          (TaskSample){ids[i], r.ri_proc_start_abstime,
                       r.ri_user_time + r.ri_system_time, r.ri_phys_footprint};
    }
  }
  free(ids);
  return written;
}
