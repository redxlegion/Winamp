/*
  A tiny dylib used by the bfc smoke test to exercise the dynamic loader
  (dlopen/dlsym/dlclose) on the current platform.
*/

int wasabi_test_symbol(void)
{
	return 0x5A5A;
}
