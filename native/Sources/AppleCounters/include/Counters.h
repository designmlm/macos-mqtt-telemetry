#pragma once
#include <stdint.h>
typedef struct CPUReport CPUReport;
CPUReport *cpu_report_open(int count);
int cpu_report_read(CPUReport *report, uint64_t *a, uint64_t *m);
void cpu_report_close(CPUReport *report);
