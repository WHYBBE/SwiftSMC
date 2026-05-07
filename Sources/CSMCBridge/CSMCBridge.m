#import "CSMCBridge.h"

#import <Foundation/Foundation.h>
#import <IOKit/hidsystem/IOHIDEventSystemClient.h>
#include <mach/mach.h>
#include <stdlib.h>
#include <string.h>

#ifndef kIOMainPortDefault
#define kIOMainPortDefault MACH_PORT_NULL
#endif

#define CSMC_KERNEL_INDEX 2
#define CSMC_CMD_READ_BYTES 5
#define CSMC_CMD_READ_INDEX 8
#define CSMC_CMD_READ_KEYINFO 9

typedef struct __IOHIDEvent *IOHIDEventRef;
typedef struct __IOHIDServiceClient *IOHIDServiceClientRef;
typedef double IOHIDFloat;

IOHIDEventSystemClientRef IOHIDEventSystemClientCreate(CFAllocatorRef allocator);
int IOHIDEventSystemClientSetMatching(IOHIDEventSystemClientRef client, CFDictionaryRef match);
IOHIDEventRef IOHIDServiceClientCopyEvent(IOHIDServiceClientRef, int64_t, int32_t, int64_t);
CFArrayRef IOHIDEventSystemClientCopyServices(IOHIDEventSystemClientRef client);
IOHIDFloat IOHIDEventGetFloatValue(IOHIDEventRef event, int32_t field);

#define IOHIDEventFieldBase(type) (type << 16)
#define kIOHIDEventTypeTemperature 15
#define kIOHIDEventTypePower 25

static uint32_t pack_key(const char *str) {
    uint32_t total = 0;
    size_t size = strlen(str);
    if (size > 4) size = 4;
    for (size_t i = 0; i < size; i++) {
        total |= (uint32_t)(unsigned char)str[i] << ((3 - i) * 8);
    }
    return total;
}

static void unpack_key(char *str, uint32_t val) {
    snprintf(str, 5, "%c%c%c%c", (val >> 24) & 0xff, (val >> 16) & 0xff, (val >> 8) & 0xff, val & 0xff);
}

kern_return_t csmc_open(io_connect_t *conn) {
    CFMutableDictionaryRef matching = IOServiceMatching("AppleSMC");
    if (!matching) return kIOReturnNoMemory;

    io_iterator_t iterator = IO_OBJECT_NULL;
    kern_return_t result = IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator);
    if (result != kIOReturnSuccess) return result;

    io_object_t device = IOIteratorNext(iterator);
    IOObjectRelease(iterator);
    if (device == IO_OBJECT_NULL) return kIOReturnNoDevice;

    result = IOServiceOpen(device, mach_task_self(), 0, conn);
    IOObjectRelease(device);
    return result;
}

kern_return_t csmc_close(io_connect_t conn) {
    return IOServiceClose(conn);
}

kern_return_t csmc_call(io_connect_t conn, uint32_t index, const CSMCKeyData *input, CSMCKeyData *output) {
    size_t inputSize = sizeof(CSMCKeyData);
    size_t outputSize = sizeof(CSMCKeyData);
    kern_return_t result = IOConnectCallStructMethod(conn, index, input, inputSize, output, &outputSize);
    if (result != kIOReturnSuccess) return result;
    if (outputSize < offsetof(CSMCKeyData, result) + sizeof(uint8_t)) return kIOReturnUnderrun;
    return kIOReturnSuccess;
}

static kern_return_t csmc_get_key_info(io_connect_t conn, uint32_t key, CSMCKeyInfo *keyInfo) {
    CSMCKeyData input;
    CSMCKeyData output;
    memset(&input, 0, sizeof(input));
    memset(&output, 0, sizeof(output));
    input.key = key;
    input.data8 = CSMC_CMD_READ_KEYINFO;
    kern_return_t result = csmc_call(conn, CSMC_KERNEL_INDEX, &input, &output);
    if (result != kIOReturnSuccess) return result;
    if (output.result != 0) return kIOReturnError;
    *keyInfo = output.keyInfo;
    return kIOReturnSuccess;
}

kern_return_t csmc_read_key(io_connect_t conn, const char *key, CSMCValue *value) {
    if (!key || !value) return kIOReturnBadArgument;
    memset(value, 0, sizeof(CSMCValue));
    strncpy(value->key, key, 4);

    uint32_t packed = pack_key(key);
    CSMCKeyInfo info;
    kern_return_t result = csmc_get_key_info(conn, packed, &info);
    if (result != kIOReturnSuccess) return result;
    if (info.dataSize > CSMC_MAX_DATA_SIZE) return kIOReturnBadArgument;

    CSMCKeyData input;
    CSMCKeyData output;
    memset(&input, 0, sizeof(input));
    memset(&output, 0, sizeof(output));
    input.key = packed;
    input.keyInfo.dataSize = info.dataSize;
    input.data8 = CSMC_CMD_READ_BYTES;

    result = csmc_call(conn, CSMC_KERNEL_INDEX, &input, &output);
    if (result != kIOReturnSuccess) return result;
    if (output.result != 0) return kIOReturnError;

    value->dataSize = info.dataSize;
    unpack_key(value->dataType, info.dataType);
    memcpy(value->bytes, output.bytes, info.dataSize);
    return kIOReturnSuccess;
}

static NSDictionary *matching(int page, int usage) {
    return @{
        @"PrimaryUsagePage": @(page),
        @"PrimaryUsage": @(usage)
    };
}

static NSArray *names_from_services(CFArrayRef servicesRef) {
    NSArray *services = (__bridge NSArray *)servicesRef;
    NSMutableArray *names = [[NSMutableArray alloc] init];
    for (id service in services) {
        IOHIDServiceClientRef client = (__bridge IOHIDServiceClientRef)service;
        NSString *name = (__bridge_transfer NSString *)IOHIDServiceClientCopyProperty(client, CFSTR("Product"));
        [names addObject:name ?: @"noname"];
    }
    return names;
}

static NSArray *values_from_services(CFArrayRef servicesRef, int eventType, BOOL divideByThousand) {
    NSArray *services = (__bridge NSArray *)servicesRef;
    NSMutableArray *values = [[NSMutableArray alloc] init];
    for (id service in services) {
        IOHIDServiceClientRef client = (__bridge IOHIDServiceClientRef)service;
        IOHIDEventRef event = IOHIDServiceClientCopyEvent(client, eventType, 0, 0);
        double value = 0.0;
        if (event) {
            value = IOHIDEventGetFloatValue(event, IOHIDEventFieldBase(eventType));
            if (divideByThousand) value /= 1000.0;
            CFRelease(event);
        }
        [values addObject:@(value)];
    }
    return values;
}

static NSString *dump_names_values(NSArray *names, NSArray *values, BOOL thermals) {
    NSMutableString *output = [[NSMutableString alloc] init];
    NSUInteger count = MIN(names.count, values.count);
    for (NSUInteger i = 0; i < count; i++) {
        NSString *name = names[i];
        double value = [values[i] doubleValue];
        if (value <= 0.0) continue;
        if (thermals && [name containsString:@"tdev"]) {
            NSRange range = [name rangeOfString:@"tdev"];
            if (range.location + 4 < name.length) {
                unichar next = [name characterAtIndex:range.location + 4];
                if (value > 130.0 && next >= '1' && next <= '9') value /= 256.0;
            }
        }
        [output appendFormat:@"%s:%lf\n", name.UTF8String, value];
    }
    return output;
}

static char *query_hid(int page, int usage, int eventType, BOOL divideByThousand, BOOL thermals) {
    char *result = strdup("");
    @autoreleasepool {
        IOHIDEventSystemClientRef system = IOHIDEventSystemClientCreate(kCFAllocatorDefault);
        if (!system) return result;
        IOHIDEventSystemClientSetMatching(system, (__bridge CFDictionaryRef)matching(page, usage));
        CFArrayRef services = IOHIDEventSystemClientCopyServices(system);
        if (services) {
            NSArray *names = names_from_services(services);
            NSArray *values = values_from_services(services, eventType, divideByThousand);
            NSString *string = dump_names_values(names, values, thermals);
            free(result);
            result = strdup(string.UTF8String ?: "");
            CFRelease(services);
        }
        CFRelease(system);
    }
    return result;
}

char *csmc_hid_currents(void) {
    return query_hid(0xff08, 2, kIOHIDEventTypePower, YES, NO);
}

char *csmc_hid_voltages(void) {
    return query_hid(0xff08, 3, kIOHIDEventTypePower, YES, NO);
}

char *csmc_hid_thermals(void) {
    return query_hid(0xff00, 5, kIOHIDEventTypeTemperature, NO, YES);
}

CSMCHIDSensorData csmc_hid_all(void) {
    CSMCHIDSensorData data = { csmc_hid_currents(), csmc_hid_voltages(), csmc_hid_thermals() };
    return data;
}

void csmc_free(void *ptr) {
    free(ptr);
}
