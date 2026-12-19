#include "JMIOKitABI.h"
#include <assert.h>
#include <stdio.h>
static unsigned calls;
static CFMutableDictionaryRef *expectedOutput;
static int32_t mock_properties(uint32_t entry, CFMutableDictionaryRef *output,
    CFAllocatorRef allocator, uint32_t options) {
    assert(entry==0x12345678);
    assert(output==expectedOutput);
    assert(allocator==kCFAllocatorDefault);
    assert(options==0);
    ++calls;
    *output=CFDictionaryCreateMutable(kCFAllocatorDefault,0,
        &kCFTypeDictionaryKeyCallBacks,&kCFTypeDictionaryValueCallBacks);
    assert(*output);
    return 0;
}
int main(void) {
    CFMutableDictionaryRef result=NULL;
    expectedOutput=&result;
    JMIOCreatePropertiesFn function=mock_properties;
    assert(JMIOCopyProperties(function,0x12345678,&result)==0);
    assert(result && calls==1);
    CFRelease(result);
    puts("PASS: IOKit properties ABI, output pointer, allocator, zero options and return code");
    return 0;
}
