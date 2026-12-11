/* mpq_replace.c — замена war3map.j в MPQ-части карты (StormLib) */
#include <stdio.h>
#include <string.h>
#include "StormLib.h"

int main(int argc, char **argv) {
    if (argc != 4) {
        fprintf(stderr, "usage: %s <in.mpq> <war3map.j> <out.mpq>\n", argv[0]);
        return 2;
    }
    HANDLE hMpq = NULL;
    if (!SFileOpenArchive(argv[1], 0, MPQ_OPEN_READ_ONLY, &hMpq)) {
        fprintf(stderr, "open in failed: %u\n", SErrGetLastError());
        return 1;
    }
    HANDLE hFile = NULL;
    if (!SFileOpenFileEx(hMpq, "war3map.j", 0, &hFile)) {
        fprintf(stderr, "war3map.j not found in archive\n");
        SFileCloseArchive(hMpq);
        return 1;
    }
    DWORD hiSize = SFileGetFileSize(hFile, NULL);
    char *buf = (char*)malloc(hiSize);
    DWORD read = 0;
    SFileReadFile(hFile, buf, hiSize, &read, NULL);
    SFileCloseFile(hFile);
    SFileCloseArchive(hMpq);
    printf("extracted war3map.j: %u bytes\n", read);

    FILE *f = fopen(argv[2], "rb");
    if (!f) { perror("script"); return 1; }
    fseek(f, 0, SEEK_END); long n = ftell(f); fseek(f, 0, SEEK_SET);
    char *jb = (char*)malloc(n);
    fread(jb, 1, n, f); fclose(f);
    printf("new war3map.j: %ld bytes\n", n);

    remove(argv[3]);
    HANDLE src = NULL;
    if (!SFileOpenArchive(argv[1], 0, MPQ_OPEN_READ_ONLY, &src)) return 1;
    if (!SFileCreateArchive(argv[3], MPQ_CREATE_ARCHIVE_V1, 2048, &hMpq)) return 1;

    FILE *lf = fopen("/var/tmp/wc3game/listfile.txt", "r");
    char line[512];
    if (!lf) { fprintf(stderr, "no listfile\n"); return 1; }
    int copied = 0;
    while (fgets(line, sizeof line, lf)) {
        size_t L = strlen(line);
        while (L && (line[L-1] == '\n' || line[L-1] == '\r')) line[--L] = 0;
        if (!L) continue;
        HANDLE in = NULL;
        if (!SFileOpenFileEx(src, line, 0, &in)) continue;
        DWORD sz = SFileGetFileSize(in, NULL);
        char *data;
        if (strcmp(line, "war3map.j") == 0) {
            data = jb; sz = (DWORD)n;
        } else {
            data = (char*)malloc(sz ? sz : 1);
            DWORD got = 0;
            SFileReadFile(in, data, sz, &got, NULL);
            sz = got;
        }
        SFileCloseFile(in);
        HANDLE out = NULL;
        if (!SFileCreateFile(hMpq, line, 0, sz, 0, MPQ_FILE_COMPRESS | MPQ_FILE_REPLACEEXISTING, &out)) {
            fprintf(stderr, "create %s failed: %u\n", line, SErrGetLastError());
        } else {
            DWORD written = 0;
            SFileWriteFile(out, data, sz, MPQ_COMPRESSION_ZLIB);
            SFileFinishFile(out);
            copied++;
        }
        if (data != jb) free(data);
    }
    fclose(lf);
    printf("copied %d files\n", copied);
    /* (listfile) — чтобы архив был самодокументированным */
    {
        FILE *lf2 = fopen("/var/tmp/wc3game/listfile.txt", "r");
        char lbuf[16384]; size_t ln = 0; int c;
        if (lf2) { while ((c = fgetc(lf2)) != EOF && ln < sizeof lbuf - 1) lbuf[ln++] = (char)c; fclose(lf2); }
        HANDLE out = NULL;
        if (SFileCreateFile(hMpq, "(listfile)", 0, (DWORD)ln, 0, MPQ_FILE_COMPRESS | MPQ_FILE_REPLACEEXISTING, &out)) {
            SFileWriteFile(out, lbuf, (DWORD)ln, MPQ_COMPRESSION_ZLIB);
            SFileFinishFile(out);
        }
    }
    SFileCloseArchive(src);
    SFileCloseArchive(hMpq);
    return 0;
}
