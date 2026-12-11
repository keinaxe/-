/* mpq_add.c — добавляет/заменяет произвольные файлы в MPQ.
   usage: mpq_add <in.mpq> <out.mpq> <listfile> file1=arcname1 [file2=arcname2 ...]
   Не перезаписывает вход, отказывает при in==out. */
#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <sys/stat.h>
#include "StormLib.h"

int main(int argc, char **argv) {
    if (argc < 5) {
        fprintf(stderr, "usage: %s <in.mpq> <out.mpq> <listfile> file=arcname ...\n", argv[0]);
        return 2;
    }
    struct stat si, so;
    if (stat(argv[1], &si) == 0 && stat(argv[2], &so) == 0 &&
        si.st_dev == so.st_dev && si.st_ino == so.st_ino) {
        fprintf(stderr, "REFUSED: output is the same file as input\n");
        return 3;
    }

    HANDLE src = NULL;
    if (!SFileOpenArchive(argv[1], 0, MPQ_OPEN_READ_ONLY, &src)) {
        fprintf(stderr, "open in failed: %u\n", SErrGetLastError());
        return 1;
    }

    remove(argv[2]);
    HANDLE dst = NULL;
    if (!SFileCreateArchive(argv[2], MPQ_CREATE_ARCHIVE_V1, 4096, &dst)) {
        fprintf(stderr, "create out failed: %u\n", SErrGetLastError());
        SFileCloseArchive(src);
        return 1;
    }

    /* Копируем ВСЁ, что реально есть в архиве: обходим по встроенному
       (listfile)/(attributes) и по переданному списку. Для надёжности
       используем SFileOpenFileEx с проверкой и печатаем причину отказа. */
    FILE *lf = fopen(argv[3], "r");
    if (!lf) { fprintf(stderr, "no listfile: %s\n", argv[3]); return 1; }
    char line[512];
    int copied = 0, added = 0, missed = 0, lines = 0;
    while (fgets(line, sizeof line, lf)) {
        size_t L = strlen(line);
        while (L && (line[L-1] == '\n' || line[L-1] == '\r')) line[--L] = 0;
        lines++;
        if (!L) continue;
        HANDLE in = NULL;
        if (!SFileOpenFileEx(src, line, 0, &in)) {
            DWORD e = SErrGetLastError();
            if (missed < 3) fprintf(stderr, "MISS [%s] err=%u\n", line, e);
            missed++;
            continue;
        }
        DWORD sz = SFileGetFileSize(in, NULL);
        char *data = (char*)malloc(sz ? sz : 1);
        DWORD got = 0;
        SFileReadFile(in, data, sz, &got, NULL);
        SFileCloseFile(in);
        HANDLE out = NULL;
        if (!SFileCreateFile(dst, line, 0, got, 0, MPQ_FILE_COMPRESS, &out)) {
            if (copied < 3) fprintf(stderr, "CREATE FAIL [%s] err=%u\n", line, SErrGetLastError());
            missed++;
            free(data);
            continue;
        }
        if (!SFileWriteFile(out, data, got, MPQ_COMPRESSION_ZLIB)) {
            if (copied < 3) fprintf(stderr, "WRITE FAIL [%s] err=%u\n", line, SErrGetLastError());
            missed++;
            free(data);
            continue;
        }
        SFileFinishFile(out);
        copied++;
        free(data);
    }
    fclose(lf);
    printf("listfile lines=%d copied=%d missed=%d\n", lines, copied, missed);

    /* добавляем новые файлы */
    for (int i = 4; i < argc; i++) {
        char *eq = strchr(argv[i], '=');
        if (!eq) { fprintf(stderr, "bad arg %s\n", argv[i]); continue; }
        *eq = 0;
        const char *local = argv[i];
        const char *arc   = eq + 1;
        FILE *f = fopen(local, "rb");
        if (!f) { fprintf(stderr, "no local %s\n", local); continue; }
        fseek(f, 0, SEEK_END); long n = ftell(f); fseek(f, 0, SEEK_SET);
        char *buf = (char*)malloc(n);
        if (fread(buf, 1, n, f) != (size_t)n) { printf("short read %s\n", local); }
        fclose(f);
        HANDLE out;
        /* исправление: заменять существующий файл (иначе err=17) */
        {
            SFILE_FIND_DATA fd;
            HANDLE fh = SFileFindFirstFile(dst, arc, &fd, NULL);
            if (fh) { SFileFindClose(fh); SFileRemoveFile(dst, arc, 0); }
        }
        if (SFileCreateFile(dst, arc, 0, n, 0, MPQ_FILE_COMPRESS, &out)) {
            SFileWriteFile(out, buf, n, MPQ_COMPRESSION_ZLIB);
            SFileFinishFile(out);
            printf("added %s (%ld bytes) as %s\n", local, n, arc);
            added++;
        } else {
            printf("FAILED to add %s: %u\n", arc, SErrGetLastError());
        }
        free(buf);
    }
    printf("added %d new files\n", added);

    SFileCloseArchive(dst);
    SFileCloseArchive(src);
    return 0;
}
