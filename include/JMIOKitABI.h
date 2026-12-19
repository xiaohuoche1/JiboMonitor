#ifndef JM_IOKIT_ABI_H
#define JM_IOKIT_ABI_H
#include <CoreFoundation/CoreFoundation.h>
#include <stdint.h>
/* IORegistryEntryCreateCFProperties(entry, properties, allocator, options).
 * The output pointer is argument TWO, never the allocator argument.
 * Keep this single ABI declaration shared by the app and root helper. */
typedef int32_t (*JMIOCreatePropertiesFn)(uint32_t entry,
    CFMutableDictionaryRef *properties, CFAllocatorRef allocator,
    uint32_t options);
static inline int32_t JMIOCopyProperties(JMIOCreatePropertiesFn function,
    uint32_t entry, CFMutableDictionaryRef *properties) {
    return function(entry, properties, kCFAllocatorDefault, 0);
}
#endif
