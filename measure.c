#include <libproc.h>
#include <sys/resource.h>
#include <sys/event.h>
#include <mach/mach_time.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
int main(int argc,char**argv){
 int pid=atoi(argv[1]),seconds=atoi(argv[2]),k=kqueue(),forks=0;
 struct kevent ev;
 EV_SET(&ev,pid,EVFILT_PROC,EV_ADD|EV_ENABLE|EV_CLEAR,NOTE_FORK,0,0);
 if(kevent(k,&ev,1,NULL,0,NULL)<0){perror("kevent");forks=-1;}
 struct rusage_info_v4 a,b;
 if(proc_pid_rusage(pid,RUSAGE_INFO_V4,(void*)&a)) {perror("start");return 1;}
 mach_timebase_info_data_t tb;mach_timebase_info(&tb);double factor=(double)tb.numer/tb.denom/1e6;
 uint64_t t=mach_absolute_time();
 while(1){
 double left=seconds-(mach_absolute_time()-t)*factor/1000;
 if(left<=0)break;
 struct timespec ts={(int)left,(long)((left-(int)left)*1e9)};
 int n=kevent(k,NULL,0,&ev,1,&ts);
 if(n==1 && ev.fflags&NOTE_FORK)forks++;
 }
 if(proc_pid_rusage(pid,RUSAGE_INFO_V4,(void*)&b)) {perror("end");return 1;}
 #define delta(field) (b.ri_##field-a.ri_##field)
 printf("sec=%d forks=%d appCPU_ms=%.1f children_ms=%.1f interrupt_wakes=%llu child_interrupt_wakes=%llu idle_wakes=%llu child_idle_wakes=%llu footprint_MB=%.2f\n",seconds,forks,(delta(user_time)+delta(system_time))*factor,(delta(child_user_time)+delta(child_system_time))*factor,delta(interrupt_wkups),delta(child_interrupt_wkups),delta(pkg_idle_wkups),delta(child_pkg_idle_wkups),b.ri_phys_footprint/1e6);
}
