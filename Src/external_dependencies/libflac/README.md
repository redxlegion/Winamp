# The flac

The plugin of the input that reads the songs of the flac (`in_flac`) needs
the library of the flac, the same way the plugin of the client of windows
needs it.

The sources of the library are in this folder, so that the player can be
built without anything else:

- the flac: <https://gitlab.xiph.org/xiph/flac> — version 1.4.3

Only the parts of it that the player needs are here: the decoder of the
flac, the metadata of it (the names of a song are in the comments of the
file, the same way they are in a song of the ogg) and the framing of the
sound, which the metadata needs.  The encoder of the flac is not here,
for the player does not write songs of the flac.

The licence of the library is the one of the BSD of the Xiph.Org
Foundation, and it is in `COPYING.Xiph`.
