#include "precomp_wasabi_bfc.h"

#include "thread.h"

#if !defined(WIN32) && !defined(LINUX) && !defined(__APPLE__)
#error port me!
#endif

#pragma warning(push)
#pragma warning(disable : 4229)

THREADCALL Thread::ThreadProc(void *param) {
  /* the thread that made it is given back the thread of it */
  Thread *th = static_cast<Thread*>(param);
  th->isrunning = true;
  int ret = th->threadProc();
  th->isrunning = false;
  /* the value of the thread is given back as the return of it */
  return reinterpret_cast<THREADCALL>(static_cast<intptr_t>(ret));
}

#pragma warning(pop)

Thread::Thread(HANDLE _parent_handle) :
  isrunning(false),
  killswitch(0),
  handle(0), parent_handle(0), nicekill(1),
  auto_close_parent(FALSE)
{
  setParentHandle(_parent_handle);
#ifdef WIN32
  handle = CreateThread(NULL, 0, ThreadProc, (LPVOID)this, CREATE_SUSPENDED, &threadid);
#endif
}

Thread::~Thread() {
  if (handle != 0) {
    if (isrunning) {
      setKillSwitch(TRUE);
      end();
      #ifdef WIN32
        CloseHandle(handle);
      #endif
    }
#ifndef WIN32
    // reap the thread so that it is fully gone before the object it runs
    // on is destroyed
    pthread_join(handle, NULL);
#endif
    handle = 0;
  }
  setParentHandle(0);
}

int Thread::start() {
  if (running()) return 1;
#ifdef WIN32
  return !(ResumeThread(handle) == 0xffffffff);
#else
  // mark the thread as running before it is created: the thread body only
  // clears the flag when it finishes, so end() is guaranteed to wait for a
  // thread that has been started
  isrunning = true;
  if (pthread_create(&handle, NULL, ThreadProc, (void *)this) != 0) {
    handle = 0;
    isrunning = false;
    return 0;
  }
  threadid = handle;
  return 1;
#endif
}

bool Thread::running() {
  return isrunning;
}

int Thread::end() {
  while (running()) Sleep(66);
  return 1;
}

int Thread::kill() {
#ifdef WIN32
  CloseHandle(handle);
#else
  if (handle != 0) pthread_cancel(handle);
#endif
  handle = 0;
  isrunning = false;
  return 1;
}

void Thread::setKillSwitch(int k) {
  killswitch = k;
}

int Thread::getKillSwitch() {
  if (killswitch) return 1;
  if (parent_handle != 0 && !parentRunning()) return 1;
  return 0;
}

THREADID Thread::getThreadId() const {
  return threadid;
}

void Thread::setParentHandle(HANDLE _parent_handle, int _auto_close) {
  if (parent_handle != 0 && auto_close_parent) {
#ifdef WIN32
    CloseHandle(parent_handle);
#else
    // POSIX thread handles are not owned resources, so there is nothing to
    // release here.
#endif
  }
  parent_handle = _parent_handle;
  auto_close_parent = _auto_close;
}

int Thread::parentRunning() {
  if (parent_handle == 0) return -1;
#ifdef WIN32
  DWORD exitcode;
  int r = GetExitCodeThread(parent_handle, &exitcode);
  if (r == 0 || exitcode != STILL_ACTIVE) return 0;
  return 1;
#else
  // POSIX has no "is this thread still alive" query, but signalling a thread
  // with signal 0 fails with ESRCH once it is gone.
  if (pthread_kill(parent_handle, 0) != 0) return 0;
  return 1;
#endif
}

void Thread::setPriority(int priority) {
    Wasabi::Std::setThreadPriority(priority, handle);
}
