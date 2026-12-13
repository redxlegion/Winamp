/*
  Checks the changes between the letters of the files of macOS and the
  wide letters of the player.

  The names of the songs and the ways to them are in UTF-8 in the files
  of macOS, and the player keeps them in the wide form.  The letters that
  are not of the latin alphabet are kept as they are, and the ones that
  are broken are made into the sign of a question.
*/

#include <stdio.h>
#include <wchar.h>

#include "../Src/Winamp/text.h"

static int g_failures = 0;

static void Check(bool condition, const char *what)
{
  if (condition)
    printf("ok: %s\n", what);
  else
  {
    printf("FAIL: %s\n", what);
    g_failures++;
  }
}

int main()
{
  /* the letters of the latin alphabet are the same in both forms */
  {
    Check(Utf8FromWide(L"The Name Of The Song") == "The Name Of The Song",
          "the letters of the latin alphabet are the same in both forms");
    Check(WideFromUtf8("The Name Of The Song") == L"The Name Of The Song",
          "the letters of the latin alphabet are the same in both forms");
  }

  /* the letters that are not of the latin alphabet are kept */
  {
    const wchar_t *wide = L"Bj\u00F6rk";
    const char *utf8 = "Bj\xc3\xb6rk";

    Check(Utf8FromWide(wide) == utf8,
          "a letter that is not of the latin alphabet is put into UTF-8");
    Check(WideFromUtf8(utf8) == wide,
          "a letter that is not of the latin alphabet is taken out of UTF-8");
  }

  /* the letters of the other parts of the alphabet are kept as well */
  {
    const wchar_t *wide = L"\u4F60\u597D\u00E5\u00E4\u00F6";
    const char *utf8 = "\xe4\xbd\xa0\xe5\xa5\xbd\xc3\xa5\xc3\xa4\xc3\xb6";

    Check(Utf8FromWide(wide) == utf8,
          "the letters of the other parts of the alphabet are put into UTF-8");
    Check(WideFromUtf8(utf8) == wide,
          "the letters of the other parts of the alphabet are taken out of UTF-8");
  }

  /* the letters that are outside of the alphabet are made into the sign
     of a question */
  {
    std::wstring wide = WideFromUtf8("\xff\xfe\xfd");

    Check(wide.size() == 3,
          "the letters that are broken are kept, one letter for every byte");
  }

  /* the letters of the latin alphabet of one byte are put into UTF-8 */
  {
    Check(Utf8FromLatin1("Bj\xf6rk") == "Bj\xc3\xb6rk",
          "the letters of the latin alphabet of one byte are put into UTF-8");
    Check(Utf8FromLatin1("Bj\xf6rk", 5) == "Bj\xc3\xb6rk",
          "the given number of the letters of the latin alphabet is put into UTF-8");
  }

  /* the letters go from one form to the other and back */
  {
    const wchar_t *wide = L"The Song \u00E4\u00F6\u00FC";

    Check(WideFromUtf8(Utf8FromWide(wide)) == wide,
          "the letters go from the wide form to the bytes and back");
  }

  printf("%s\n", g_failures ? "FAIL" : "OK");
  return g_failures ? 1 : 0;
}
