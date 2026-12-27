#include "Counters.h"
#include <CoreFoundation/CoreFoundation.h>
#include <stdio.h>
#include <stdlib.h>

// Private IOReport interfaces. Keep the optional subscription local to a single
// sampling window. Neither the app nor the CLI modifies hardware counters.
extern CFDictionaryRef IOReportCopyChannelsInGroup(CFStringRef,CFStringRef,uint64_t,uint64_t,uint64_t) __attribute__((weak_import));
extern CFTypeRef IOReportCreateSubscription(void*,CFMutableDictionaryRef,CFMutableDictionaryRef*,uint64_t,CFTypeRef) __attribute__((weak_import));
extern CFDictionaryRef IOReportCreateSamples(CFTypeRef,CFMutableDictionaryRef,CFTypeRef) __attribute__((weak_import));
extern CFStringRef IOReportChannelGetChannelName(CFDictionaryRef) __attribute__((weak_import));
extern int64_t IOReportSimpleGetIntegerValue(CFDictionaryRef,int) __attribute__((weak_import));

struct CPUReport {
    int count;
    CFMutableDictionaryRef channels, active;
    CFTypeRef sub;
};

void cpu_report_close(CPUReport *r) {
    if (!r) return;
    if (r->sub) CFRelease(r->sub);
    if (r->active) CFRelease(r->active);
    if (r->channels) CFRelease(r->channels);
    free(r);
}

CPUReport *cpu_report_open(int count) {
    if (count < 1 || count > 128 || !IOReportCopyChannelsInGroup ||
        !IOReportCreateSubscription || !IOReportCreateSamples ||
        !IOReportChannelGetChannelName || !IOReportSimpleGetIntegerValue) return NULL;
    CFDictionaryRef d=IOReportCopyChannelsInGroup(CFSTR("pmtelemetry_cpu"),CFSTR("msr"),0,0,0);
    if (!d) return NULL;
    CPUReport *r=calloc(1,sizeof(*r));
    if (r) r->channels=CFDictionaryCreateMutableCopy(NULL,0,d);
    CFRelease(d);
    if (!r || !r->channels) { cpu_report_close(r); return NULL; }
    r->count=count;
    r->sub=IOReportCreateSubscription(NULL,r->channels,&r->active,0,NULL);
    if (!r->sub) { cpu_report_close(r); return NULL; }
    return r;
}

int cpu_report_read(CPUReport *r,uint64_t *a,uint64_t *m) {
    if (!r || !a || !m) return 0;
    CFDictionaryRef s=IOReportCreateSamples(r->sub,r->channels,NULL);
    if (!s) return 0;
    CFArrayRef ar=CFDictionaryGetValue(s,CFSTR("IOReportChannels"));
    if (!ar || CFGetTypeID(ar)!=CFArrayGetTypeID()) { CFRelease(s); return 0; }
    int count=0;
    for (CFIndex i=0;ar && i<CFArrayGetCount(ar);++i) {
        CFDictionaryRef ch=CFArrayGetValueAtIndex(ar,i);
        if (!ch || CFGetTypeID(ch)!=CFDictionaryGetTypeID()) continue;
        CFStringRef k=IOReportChannelGetChannelName(ch);
        char key[128],type,end;
        int idx;
        if(!k || CFGetTypeID(k)!=CFStringGetTypeID() || !CFStringGetCString(k,key,sizeof(key),kCFStringEncodingUTF8)) continue;
        if(sscanf(key,"MSR_IA32_%cCNT %d%c",&type,&idx,&end)!=2 || idx<0 || idx>=r->count) continue;
        if(type!='A' && type!='M') continue;
        int64_t v=IOReportSimpleGetIntegerValue(ch,0);
        if(v<0) continue;
        uint64_t *slot=(type=='A'?a:m)+idx;
        if (*slot!=UINT64_MAX) { count=-1; break; }
        *slot=(uint64_t)v;
        count++;
    }
    CFRelease(s);
    return count>0; // Missing pairs remain UINT64_MAX for the Swift validator.
}
