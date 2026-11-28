#include <stdio.h>
#include <time.h>
static double work(long n){ double a=1.000001,b=0.999999,acc=0;
  for(long i=0;i<n;i++){acc+=a*b;a*=1.0000001;b*=0.9999999;} return acc; }
int main(void){ long n=60000000; struct timespec t0,t1;
  clock_gettime(CLOCK_MONOTONIC,&t0); volatile double r=work(n); clock_gettime(CLOCK_MONOTONIC,&t1);
  double s=(t1.tv_sec-t0.tv_sec)+(t1.tv_nsec-t0.tv_nsec)/1e9;
  printf("%.3f s\n", s); (void)r; return 0; }
