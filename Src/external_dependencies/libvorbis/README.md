# The ogg and the vorbis

The plugin of the input that reads the songs of the ogg (`in_vorbis`) needs
the library of the ogg and the library of the vorbis, the same way the
plugin of the client of windows needs them.

The sources of the libraries are in this folder, so that the player can be
built without anything else:

- the ogg: <https://gitlab.xiph.org/xiph/ogg> — version 1.3.5
- the vorbis: <https://github.com/xiph/vorbis> — version 1.3.7

Only the parts of them that the plugin needs are here: the ogg itself, the
decoder of the vorbis and the file of the vorbis.  The encoder of the
vorbis is not here, for the player does not write songs of the ogg.

The licence of the libraries is the one of the BSD of the Xiph.Org
Foundation, and it is in `COPYING.ogg` and `COPYING.vorbis`.
