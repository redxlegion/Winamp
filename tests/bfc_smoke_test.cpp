/*
  Runtime smoke test for the macOS port of the Wasabi bfc core.

  Exercises the pieces that were ported: the platform layer, threads,
  critical sections, dynamic library loading, file I/O, string conversion
  and the UTF-8 helpers.
*/

#include <bfc/platform/platform.h>
#include <bfc/wasabi_std.h>
#include <bfc/thread.h>
#include <bfc/critsec.h>
#include <bfc/loadlib.h>
#include <bfc/std_file.h>
#include <bfc/std_keyboard.h>
#include <bfc/string/utf8.h>
#include <bfc/string/StringW.h>
#include <bfc/string/bfcstring.h>

#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <unistd.h>

#include <atomic>
#include <locale.h>
#include <string>
#include <thread>

static int failures = 0;

#define CHECK(cond, ...) do { \
    if (!(cond)) { failures++; printf("FAIL: "); printf(__VA_ARGS__); printf("\n"); } \
    else { printf("ok:   "); printf(__VA_ARGS__); printf("\n"); } \
} while (0)

/* ---- a thread that bumps a counter under a critical section ---------- */

static CriticalSection &g_cs() { static CriticalSection instance; return instance; }
static volatile int g_counter = 0;

class CountingThread : public Thread {
public:
  CountingThread() = default;
  int threadProc() override {
    for (int i = 0; i < 1000; i++) {
      InCriticalSection lock(&g_cs());
      g_counter++;
    }
    return 0;
  }
};

/* ---- a shared library that exports a symbol we can look up ----------- */

int wasabi_test_symbol(void) { return 0x5A5A; }

/* ---------------------------------------------------------------------- */

static void test_geometry(void)
{
  RECT r;
  r.left = 10; r.top = 20; r.right = 110; r.bottom = 70;
  CGRect cg = CGRectFromRECT(&r);
  CHECK(cg.origin.x == 10 && cg.origin.y == 20 &&
        cg.size.width == 100 && cg.size.height == 50, "CGRectFromRECT");

  RECT back = RECTFromCGRect(&cg);
  CHECK(back.left == 10 && back.top == 20 && back.right == 110 && back.bottom == 70,
        "RECTFromCGRect");

  POINT p; p.x = 5; p.y = 9;
  CGPoint cgp = CGPointFromPOINT(&p);
  CHECK(cgp.x == 5 && cgp.y == 9, "CGPointFromPOINT");

  CHECK(MulDiv(100, 3, 4) == 75, "MulDiv");
  CHECK(RGBA(1, 2, 3, 4) == 0x04030201u, "RGBA packing");
}

static void test_strings(void)
{
  CHECK(WCSICMP(L"Hello", L"hello") == 0, "WCSICMP is case insensitive");
  CHECK(WCSICMP(L"a", L"b") < 0, "WCSICMP ordering");
  CHECK(WCSNICMP(L"HelloWorld", L"helloworld", 5) == 0, "WCSNICMP");
  CHECK(STRICMP("Hello", "hello") == 0, "STRICMP");
  CHECK(STRLEN("abcd") == 4, "STRLEN");
  CHECK(WCSIPREFIX(L"foobar", L"foo"), "WCSIPREFIX");

  StringW w(L"wide");
  CHECK(wcscmp(w.getValue(), L"wide") == 0, "StringW construction");

  /* UTF-8 <-> wide round trip, including a 4 byte code point */
  const char *utf8 = "caf\xC3\xA9 \xF0\x9F\x8E\xB5";   /* cafe + U+1F3B5 */
  wchar_t *wide = UTF8_to_WCHAR(utf8);
  CHECK(wide != nullptr, "UTF8_to_WCHAR returned a string");
  if (wide) {
    CHECK(wcslen(wide) == 6, "UTF8_to_WCHAR length");
    char *back = WCHAR_to_UTF8(wide);
    CHECK(back && strcmp(back, utf8) == 0, "UTF8 -> wide -> UTF8 round trip");
    free(back);
    free(wide);
  }
}

static void test_numbers(void)
{
  /*
    The numbers of the player are written the way the C locale writes
    them, whatever the locale of the process is, and the locale of the
    process is not changed while they are written: another thread writes
    its own numbers at the same time.
  */
  const bool comma = setlocale(LC_NUMERIC, "de_DE.UTF-8") != nullptr;

  const char *before = setlocale(LC_NUMERIC, NULL);
  const std::string kept = before ? before : "C";

  StringPrintf narrow(1.5);
  StringPrintfW wide(1.5);

  CHECK(!comma || strcmp(narrow.getValue(), "1.500000") == 0,
        "a number is written with a point, whatever the locale is (%s)", narrow.getValue());
  CHECK(!comma || wcscmp(wide.getValue(), L"1.500000") == 0,
        "a wide number is written with a point, whatever the locale is");

  const char *after = setlocale(LC_NUMERIC, NULL);
  CHECK(kept == (after ? after : "C"), "the locale of the process is the same after it");

  if (comma)
  {
    std::atomic<bool> go(true);
    std::atomic<bool> seen(false);

    std::thread other([&go, &seen] {
      while (go.load())
      {
        char text[64];
        snprintf(text, sizeof(text), "%f", 1.5);
        if (text[1] == '.')
          seen.store(true);
      }
    });

    for (int at = 0; at < 20000; at++)
    {
      StringPrintf number(1.5);
      (void)number;
    }

    go.store(false);
    other.join();

    CHECK(!seen.load(),
          "the locale of the process is not changed while the numbers are written");
  }

  setlocale(LC_NUMERIC, kept.c_str());
}

static void test_files(void)
{
  const wchar_t *path = L"/tmp/wasabi_macos_smoke.txt";
  OSFILETYPE f = WFOPEN(path, L"w");
  CHECK(f != OPEN_FAILED, "WFOPEN for writing");
  if (f == OPEN_FAILED) return;

  const char *payload = "wasabi";
  CHECK(FWRITE(payload, 1, 6, f) == 6, "FWRITE");
  CHECK(FCLOSE(f) == 0, "FCLOSE");

  f = WFOPEN(path, L"r");
  CHECK(f != OPEN_FAILED, "WFOPEN for reading");
  if (f == OPEN_FAILED) return;

  char buf[16] = {0};
  CHECK(FREAD(buf, 1, 5, f) == 5, "FREAD");
  CHECK(strcmp(buf, "wasab") == 0, "FREAD content");
  CHECK(FTELL(f) == 5, "FTELL");
  CHECK(FGETSIZE(f) == 6, "FGETSIZE");
  FCLOSE(f);

  CHECK(FEXISTS("/tmp/wasabi_macos_smoke.txt") == 1, "FEXISTS");
  CHECK(UNLINK(L"/tmp/wasabi_macos_smoke.txt") == 1, "UNLINK");
}

static void test_threads(void)
{
  g_counter = 0;
  CountingThread a, b;
  CHECK(a.start() == 1, "thread A started");
  CHECK(b.start() == 1, "thread B started");
  a.end();
  b.end();
  CHECK(g_counter == 2000, "threads ran under the critical section (got %d)", g_counter);

  /* the mutex must be recursive: locking it twice from the same thread
     has to work, otherwise the code deadlocks */
  g_cs().enter();
  g_cs().enter();
  g_cs().leave();
  g_cs().leave();
  CHECK(1, "critical section is recursive");
}

#ifndef WASABI_SMOKE_TESTLIB_DIR
#define WASABI_SMOKE_TESTLIB_DIR "/tmp"
#endif

static void test_dynlib(void)
{
  Library lib;
  wchar_t path[512];
  swprintf(path, 512, L"%s/bfc_smoke_testlib.dylib", WASABI_SMOKE_TESTLIB_DIR);
  CHECK(lib.load(path) == 1, "dlopen of a dylib");
  void *sym = lib.getProcAddress("wasabi_test_symbol");
  CHECK(sym != nullptr, "dlsym of an exported symbol");
  if (sym) {
    int (*fn)(void) = (int (*)(void))sym;
    CHECK(fn() == 0x5A5A, "calling the exported symbol");
  }
  lib.unload();
}

int main(int argc, char **argv)
{
  printf("--- Wasabi bfc macOS smoke test ---\n");

  test_geometry();
  test_strings();
  test_numbers();
  test_files();
  test_threads();
  test_dynlib();

  printf("--- %d failure(s) ---\n", failures);
  return failures ? 1 : 0;
}
