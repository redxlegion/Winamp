#include "../precomp_wasabi_bfc.h"
#include "readdir.h"
#include <bfc/string/utf8.h>

#ifdef _WIN32
#include <shlwapi.h>
#endif

#ifndef _WIN32
#include <dirent.h>
#include <sys/stat.h>
#endif

//PORT
ReadDir::ReadDir( const wchar_t *_path, const wchar_t *_match, bool _skipdots ) : skipdots( _skipdots ), first( 1 ), path( _path ), match( _match )
{
#ifdef WIN32
    files = INVALID_HANDLE_VALUE;
    ZERO( data );
#else
    d = NULL;
    de = NULL;
    ZERO( st );
#endif
    if ( match.isempty() )
        match = MATCHALLFILES;
}

ReadDir::~ReadDir()
{
    //PORT
#ifdef WIN32
    if ( files != INVALID_HANDLE_VALUE ) FindClose( files );
#else
    if ( d != NULL ) closedir( d );
#endif
}

int ReadDir::next()
{
    //PORT
#ifdef WIN32
    for ( ;;)
    {
        if ( first )
        {
            wchar_t fullpath[ MAX_PATH ];
            PathCombineW( fullpath, path.getValue(), match.getValue() );
            files = FindFirstFileW( fullpath, &data );
        }
        if ( files == INVALID_HANDLE_VALUE ) return 0;
        if ( first )
        {
            first = 0;
            if ( skipdots && ( isDotDir() || isDotDotDir() ) ) continue;
            return 1;
        }
        if ( !FindNextFileW( files, &data ) ) return 0;

        if ( skipdots && ( isDotDir() || isDotDotDir() ) ) continue;
        return 1;
    }
#endif//WIN32
#ifndef WIN32
    if ( first || d == NULL )
    {
        char *utf8path = WCHAR_to_UTF8( path.getValue() );
        if ( !utf8path ) return 0;
        d = opendir( utf8path );
        free( utf8path );
        if ( !d ) return 0;
        first = 0;
    }

    while ( 1 )
    {
        de = readdir( d );
        if ( !de )
        {
            closedir( d );
            d = NULL;
            return 0;
        }

        // the directory entry name is UTF-8, the rest of the API is wide
        wchar_t *wname = UTF8_to_WCHAR( de->d_name );
        if ( !wname ) continue;
        filename = wname;
        free( wname );

        // build the full path so that we can stat the entry
        char *utf8path = WCHAR_to_UTF8( path.getValue() );
        if ( !utf8path ) continue;
        size_t need = strlen( utf8path ) + strlen( de->d_name ) + 2;
        char *full = (char *)malloc( need );
        if ( !full )
        {
            free( utf8path );
            continue;
        }
        snprintf( full, need, "%s/%s", utf8path, de->d_name );
        free( utf8path );

        int statres = stat( full, &st );
        free( full );
        if ( statres == -1 ) continue;

        if ( skipdots && ( isDotDir() || isDotDotDir() ) ) continue;

        if ( !Wasabi::Std::match( match.getValue(), filename.getValue() ) ) continue;

        return 1;
    }
#endif
}

const wchar_t *ReadDir::getFilename()
{
    if ( first ) if ( !next() ) return NULL;
    //PORT
#ifdef WIN32
    return data.cFileName;
#else
    return filename.getValue();
#endif
}

int ReadDir::isDir()
{
    //PORT
#ifdef WIN32
    if ( files == INVALID_HANDLE_VALUE ) return 0;
    return !!( data.dwFileAttributes & FILE_ATTRIBUTE_DIRECTORY );
#else
    if ( d == NULL ) return 0;
    return !!( st.st_mode & S_IFDIR );
#endif
}

int ReadDir::isReadonly()
{
    //PORT
#ifdef WIN32
    if ( files == INVALID_HANDLE_VALUE ) return 0;
    return !!( data.dwFileAttributes & FILE_ATTRIBUTE_READONLY );

#else
    if ( d == NULL ) return 0;
    return !!( st.st_mode & S_IWUSR ) == 0;
#endif
}

int ReadDir::isDotDir()
{
    //PORT
#ifdef WIN32
    if ( files == INVALID_HANDLE_VALUE ) return 0;
    return ( data.cFileName[ 0 ] == '.' && data.cFileName[ 1 ] == 0 );
#else
    if ( d == NULL ) return 0;
    const wchar_t *name = filename.getValue();
    return ( name[ 0 ] == '.' && name[ 1 ] == 0 );
#endif
}

int ReadDir::isDotDotDir()
{
    //PORT
#ifdef WIN32
    if ( files == INVALID_HANDLE_VALUE ) return 0;
    return ( data.cFileName[ 0 ] == '.' && data.cFileName[ 1 ] == '.' && data.cFileName[ 2 ] == 0 );
#else
    if ( d == NULL ) return 0;
    const wchar_t *name = filename.getValue();
    return ( name[ 0 ] == '.' && name[ 1 ] == '.' && name[ 2 ] == 0 );
#endif
}
