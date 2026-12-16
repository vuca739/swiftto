#pragma once
#include <stddef.h>
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct STTorrentEngine STTorrentEngine;
STTorrentEngine *STTorrentCreate(const char *saveDirectory);
int32_t STTorrentStartMagnet(STTorrentEngine *engine, const char *magnetURI);
int32_t STTorrentStartTorrentFile(STTorrentEngine *engine, const char *torrentFilePath);
int32_t STTorrentGetFileCount(STTorrentEngine *engine);
int32_t STTorrentGetFileInfo(STTorrentEngine *engine, int32_t fileIndex, char *name, size_t capacity, uint64_t *size);
intptr_t STTorrentReadAt(STTorrentEngine *engine, int32_t fileIndex, uint64_t offset, uint8_t *destination, size_t length);
void STTorrentStop(STTorrentEngine *engine);
void STTorrentDestroy(STTorrentEngine *engine);
#ifdef __cplusplus
}
#endif
