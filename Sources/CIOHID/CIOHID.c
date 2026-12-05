#include "CIOHID.h"

// Private IOKit symbols (exported by IOKit.framework, not declared in public headers).
typedef struct __IOHIDEvent *IOHIDEventRef;
typedef struct __IOHIDServiceClient *IOHIDServiceClientRef;
typedef struct __IOHIDEventSystemClient *IOHIDEventSystemClientRef;

extern IOHIDEventSystemClientRef IOHIDEventSystemClientCreate(CFAllocatorRef allocator);
extern int IOHIDEventSystemClientSetMatching(IOHIDEventSystemClientRef client, CFDictionaryRef match);
extern CFArrayRef IOHIDEventSystemClientCopyServices(IOHIDEventSystemClientRef client);
extern IOHIDEventRef IOHIDServiceClientCopyEvent(IOHIDServiceClientRef service, int64_t type,
                                                 int32_t options, int64_t timestamp);
extern CFTypeRef IOHIDServiceClientCopyProperty(IOHIDServiceClientRef service, CFStringRef key);
extern double IOHIDEventGetFloatValue(IOHIDEventRef event, int32_t field);

static const int kAppleVendorUsagePage = 0xff00;
static const int kAppleVendorTemperatureUsage = 0x0005;
static const int64_t kIOHIDEventTypeTemperature = 15;
#define IOHID_EVENT_FIELD_BASE(type) ((int32_t)((type) << 16))

const CFStringRef SaharaSensorNameKey = CFSTR("name");
const CFStringRef SaharaSensorCelsiusKey = CFSTR("celsius");

static CFDictionaryRef CreateMatchingDictionary(void) {
    CFNumberRef page = CFNumberCreate(kCFAllocatorDefault, kCFNumberIntType, &kAppleVendorUsagePage);
    CFNumberRef usage = CFNumberCreate(kCFAllocatorDefault, kCFNumberIntType, &kAppleVendorTemperatureUsage);
    const void *keys[] = {CFSTR("PrimaryUsagePage"), CFSTR("PrimaryUsage")};
    const void *values[] = {page, usage};
    CFDictionaryRef matching = CFDictionaryCreate(kCFAllocatorDefault, keys, values, 2,
                                                  &kCFTypeDictionaryKeyCallBacks,
                                                  &kCFTypeDictionaryValueCallBacks);
    CFRelease(page);
    CFRelease(usage);
    return matching;
}

CFArrayRef SaharaCopyTemperatureReadings(void) {
    IOHIDEventSystemClientRef client = IOHIDEventSystemClientCreate(kCFAllocatorDefault);
    if (client == NULL) {
        return NULL;
    }

    CFDictionaryRef matching = CreateMatchingDictionary();
    IOHIDEventSystemClientSetMatching(client, matching);
    CFRelease(matching);

    CFArrayRef services = IOHIDEventSystemClientCopyServices(client);
    if (services == NULL) {
        CFRelease(client);
        return NULL;
    }

    CFMutableArrayRef readings = CFArrayCreateMutable(kCFAllocatorDefault, 0, &kCFTypeArrayCallBacks);
    CFIndex count = CFArrayGetCount(services);
    for (CFIndex i = 0; i < count; i++) {
        IOHIDServiceClientRef service = (IOHIDServiceClientRef)CFArrayGetValueAtIndex(services, i);
        if (service == NULL) {
            continue;
        }

        CFTypeRef name = IOHIDServiceClientCopyProperty(service, CFSTR("Product"));
        if (name == NULL) {
            continue;
        }
        if (CFGetTypeID(name) != CFStringGetTypeID()) {
            CFRelease(name);
            continue;
        }

        IOHIDEventRef event = IOHIDServiceClientCopyEvent(service, kIOHIDEventTypeTemperature, 0, 0);
        if (event == NULL) {
            CFRelease(name);
            continue;
        }

        double celsius = IOHIDEventGetFloatValue(event, IOHID_EVENT_FIELD_BASE(kIOHIDEventTypeTemperature));
        CFRelease(event);

        CFNumberRef value = CFNumberCreate(kCFAllocatorDefault, kCFNumberDoubleType, &celsius);
        const void *keys[] = {SaharaSensorNameKey, SaharaSensorCelsiusKey};
        const void *values[] = {name, value};
        CFDictionaryRef entry = CFDictionaryCreate(kCFAllocatorDefault, keys, values, 2,
                                                   &kCFTypeDictionaryKeyCallBacks,
                                                   &kCFTypeDictionaryValueCallBacks);
        CFArrayAppendValue(readings, entry);
        CFRelease(entry);
        CFRelease(value);
        CFRelease(name);
    }

    CFRelease(services);
    CFRelease(client);
    return readings;
}
