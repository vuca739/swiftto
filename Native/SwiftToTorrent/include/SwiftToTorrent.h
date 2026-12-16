#pragma once

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct STTorrentEngine STTorrentEngine;

typedef enum STTorrentResult {
    ST_TORRENT_OK = 0,
    ST_TORRENT_INVALID_ARGUMENT = -1,
    ST_TORRENT_INVALID_STATE = -2,
    ST_TORRENT_ENGINE_ERROR = -3,
    ST_TORRENT_TIMEOUT = -4,
    ST_TORRENT_BUFFER_TOO_SMALL = -5,
    ST_TORRENT_NOT_READY = -6
} STTorrentResult;

typedef struct STTorrentStatus {
    int32_t hasMetadata;
    int32_t peerCount;
    int32_t downloadRateBytesPerSecond;
    int32_t pieceLength;
    int32_t pieceCount;
    int64_t totalWantedBytes;
    int64_t downloadedWantedBytes;
} STTorrentStatus;

/// Creates a single-session engine. The save directory must already exist.
STTorrentEngine* STTorrentCreate(const char* saveDirectory);

/// Adds one magnet link. Any previous torrent in this engine is removed first.
int32_t STTorrentStartMagnet(STTorrentEngine* engine, const char* magnetURI);

/// Adds a local .torrent metadata file from the app's document picker.
int32_t STTorrentStartTorrentFile(STTorrentEngine* engine, const char* torrentFilePath);

/// Stops and removes the current torrent, keeping the session alive.
void STTorrentStop(STTorrentEngine* engine);

/// Destroys the session and releases all native resources.
void STTorrentDestroy(STTorrentEngine* engine);

int32_t STTorrentGetStatus(STTorrentEngine* engine, STTorrentStatus* status);
int32_t STTorrentGetFileCount(STTorrentEngine* engine);
int32_t STTorrentGetFilePath(
    STTorrentEngine* engine,
    int32_t fileIndex,
    char* destination,
    size_t destinationCapacity
);
int64_t STTorrentGetFileSize(STTorrentEngine* engine, int32_t fileIndex);

/// Disables all other payload files and enables only the selected file.
int32_t STTorrentSelectFile(STTorrentEngine* engine, int32_t fileIndex);

/// Returns the selected file's absolute byte offset within the torrent payload.
int64_t STTorrentGetFileOffset(STTorrentEngine* engine, int32_t fileIndex);

/// Maps a byte range in a selected torrent file to its first and last pieces.
int32_t STTorrentMapFileRange(
    STTorrentEngine* engine,
    int32_t fileIndex,
    int64_t fileOffset,
    int64_t length,
    int32_t* firstPiece,
    int32_t* lastPiece
);

/// Gives a bounded priority window to pieces needed for playback.
int32_t STTorrentPrioritizePieces(
    STTorrentEngine* engine,
    int32_t firstPiece,
    int32_t lastPiece,
    int32_t deadlineStepMilliseconds
);

/// Waits for a complete piece, reads it from libtorrent storage and copies it
/// into the caller's buffer. Call from a background queue, never the UI thread.
int32_t STTorrentReadPiece(
    STTorrentEngine* engine,
    int32_t pieceIndex,
    uint32_t timeoutMilliseconds,
    uint8_t* destination,
    size_t destinationCapacity,
    size_t* bytesRead
);

#ifdef __cplusplus
}
#endif
