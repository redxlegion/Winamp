#include "../precomp_wasabi_bfc.h"
#include <bfc/wasabi_std.h>
#include "pathparse.h"

/* the cutting of a string that keeps its own place */
#ifdef WIN32
#define PATHPARSE_STRTOK strtok_s
#else
#define PATHPARSE_STRTOK strtok_r
#endif

PathParser::PathParser(const char *_str, const char *sep, int uniquestrs) :
  processed(FALSE), str(_str ? _str : ""), separators(sep), uniques(uniquestrs)
{
  ASSERT(sep != NULL);
}

int PathParser::getNumStrings() {
  process();
  return strings.getNumItems();
}

char *PathParser::enumString(int i) {
  process();
  return strings[i];
}

char *PathParser::enumStringSafe(int i, const char *def_val) {
  char *ret = enumString(i);
  if (ret == NULL) ret = (char *)def_val;
  return ret;
}

void PathParser::process() {
  if (processed) return;
  processed = 1;
  preProcess(str);
  char *nonconst = str.getNonConstVal();

  // the state of the cutting is kept here and not in the function, so
  // that two threads can cut a path at the same time
  char *state = NULL;
  char *pt = PATHPARSE_STRTOK(nonconst, separators, &state);
  if (pt == NULL) return;
  postProcess(pt);
  strings.addItem(pt);
  for (;;) {
    char *pt = PATHPARSE_STRTOK(NULL, separators, &state);
    if (pt == NULL) break;
    postProcess(pt);
    if (uniques) {
      int exists = 0;
      foreach(strings)
        if (STRCASEEQL(strings.getfor(), pt)) {
          exists=1;
          break;
        }
      endfor;
      if (exists) continue;
    }
    strings.addItem(pt);
  }
}

