#include "Counters.h"
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>
#include <sys/socket.h>
#include <sys/sysctl.h>
#include <net/if.h>
#include <net/route.h>

// Use the 64-bit route counters instead of the 32-bit getifaddrs counters.
int nf_read(NFRow *rows, int capacity) {
    int mib[] = {CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0};
    size_t length = 0;
    if (sysctl(mib, 6, NULL, &length, NULL, 0) != 0 || !length) return -1;
    char *buffer = malloc(length);
    if (!buffer) return -1;
    if (sysctl(mib, 6, buffer, &length, NULL, 0) != 0) { free(buffer); return -1; }
    int count = 0;
    for (size_t offset = 0; offset + 4 <= length && count < capacity;) {
        struct if_msghdr2 msg = {0};
        memcpy(&msg, buffer + offset, 4);
        if (msg.ifm_msglen < 4 || msg.ifm_msglen > length - offset) break;
        if (msg.ifm_type == RTM_IFINFO2 && msg.ifm_msglen >= sizeof(msg)) {
            memcpy(&msg, buffer + offset, sizeof(msg));
            if ((msg.ifm_flags & IFF_UP) && !(msg.ifm_flags & IFF_LOOPBACK)
                    && if_indextoname(msg.ifm_index, rows[count].name)) {
                rows[count].received = msg.ifm_data.ifi_ibytes;
                rows[count].sent = msg.ifm_data.ifi_obytes;
                ++count;
            }
        }
        offset += msg.ifm_msglen;
    }
    free(buffer);
    return count;
}
