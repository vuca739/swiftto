#include "SwiftToTorrent.h"

#include <algorithm>
#include <chrono>
#include <cstring>
#include <limits>
#include <memory>
#include <mutex>
#include <string>
#include <vector>


#include "libtorrent/alert.hpp"
#include "libtorrent/alert_types.hpp"
#include "libtorrent/magnet_uri.hpp"
#include "libtorrent/session.hpp"
#include "libtorrent/session_params.hpp"
#include "libtorrent/settings_pack.hpp"
#include "libtorrent/torrent_handle.hpp"
#include "libtorrent/torrent_info.hpp"

namespace lt = libtorrent;

struct STTorrentEngine {
    explicit STTorrentEngine(std::string path)
        : saveDirectory(std::move(path)), session(makeSessionParams()) {}

    static lt::session_params makeSessionParams() {
        lt::settings_pack settings;
        settings.set_bool(lt::settings_pack::enable_dht, true);
        settings.set_bool(lt::settings_pack::enable_lsd, false);
        settings.set_bool(lt::settings_pack::enable_upnp, false);
        settings.set_bool(lt::settings_pack::enable_natpmp, false);
        settings.set_int(lt::settings_pack::connections_limit, 16);
        settings.set_int(lt::settings_pack::active_downloads, 1);
        settings.set_int(lt::settings_pack::active_seeds, 1);
        settings.set_int(lt::settings_pack::alert_queue_size, 1000);
        return lt::session_params(std::move(settings));
    }

    std::string saveDirectory;
    lt::session session;
    lt::torrent_handle handle;
    std::mutex mutex;
};

static int32_t invalidState() {
    return ST_TORRENT_INVALID_STATE;
}

extern "C" {

STTorrentEngine* STTorrentCreate(const char* saveDirectory) {
    if (saveDirectory == nullptr || saveDirectory[0] == '\0') return nullptr;
    try {
        return new STTorrentEngine(saveDirectory);
    } catch (...) {
        return nullptr;
    }
}

int32_t STTorrentStartMagnet(STTorrentEngine* engine, const char* magnetURI) {
    if (engine == nullptr || magnetURI == nullptr || magnetURI[0] == '\0') {
        return ST_TORRENT_INVALID_ARGUMENT;
    }

    std::lock_guard<std::mutex> lock(engine->mutex);
    try {
        if (engine->handle.is_valid()) {
            engine->session.remove_torrent(engine->handle);
            engine->handle = lt::torrent_handle();
        }

        lt::add_torrent_params params;
        lt::error_code error;
        lt::parse_magnet_uri(magnetURI, params, error);
        if (error) return ST_TORRENT_INVALID_ARGUMENT;

        params.save_path = engine->saveDirectory;
        params.max_connections = 16;
        engine->handle = engine->session.add_torrent(std::move(params), error);
        if (error || !engine->handle.is_valid()) return ST_TORRENT_ENGINE_ERROR;
        return ST_TORRENT_OK;
    } catch (...) {
        return ST_TORRENT_ENGINE_ERROR;
    }
}

int32_t STTorrentStartTorrentFile(STTorrentEngine* engine, const char* torrentFilePath) {
    if (engine == nullptr || torrentFilePath == nullptr || torrentFilePath[0] == '\0') {
        return ST_TORRENT_INVALID_ARGUMENT;
    }

    std::lock_guard<std::mutex> lock(engine->mutex);
    try {
        if (engine->handle.is_valid()) {
            engine->session.remove_torrent(engine->handle);
            engine->handle = lt::torrent_handle();
        }

        lt::error_code error;
        auto info = std::make_shared<lt::torrent_info>(std::string(torrentFilePath), error);
        if (error || !info->is_valid()) return ST_TORRENT_INVALID_ARGUMENT;

        lt::add_torrent_params params;
        params.ti = std::move(info);
        params.save_path = engine->saveDirectory;
        params.max_connections = 16;
        engine->handle = engine->session.add_torrent(std::move(params), error);
        if (error || !engine->handle.is_valid()) return ST_TORRENT_ENGINE_ERROR;
        return ST_TORRENT_OK;
    } catch (...) {
        return ST_TORRENT_ENGINE_ERROR;
    }
}

void STTorrentStop(STTorrentEngine* engine) {
    if (engine == nullptr) return;
    std::lock_guard<std::mutex> lock(engine->mutex);
    try {
        if (engine->handle.is_valid()) {
            engine->session.remove_torrent(engine->handle);
            engine->handle = lt::torrent_handle();
        }
    } catch (...) {
        engine->handle = lt::torrent_handle();
    }
}

void STTorrentDestroy(STTorrentEngine* engine) {
    delete engine;
}

int32_t STTorrentGetStatus(STTorrentEngine* engine, STTorrentStatus* output) {
    if (engine == nullptr || output == nullptr) return ST_TORRENT_INVALID_ARGUMENT;
    std::lock_guard<std::mutex> lock(engine->mutex);
    try {
        if (!engine->handle.is_valid()) return invalidState();

        const lt::torrent_status status = engine->handle.status();
        output->hasMetadata = status.has_metadata ? 1 : 0;
        output->peerCount = status.num_peers;
        output->downloadRateBytesPerSecond = status.download_rate;
        output->totalWantedBytes = status.total_wanted;
        output->downloadedWantedBytes = status.total_wanted_done;
        output->pieceLength = 0;
        output->pieceCount = 0;

        if (status.has_metadata) {
            const auto info = engine->handle.torrent_file();
            if (info) {
                output->pieceLength = info->piece_length();
                output->pieceCount = info->num_pieces();
            }
        }
        return ST_TORRENT_OK;
    } catch (...) {
        return ST_TORRENT_ENGINE_ERROR;
    }
}

int32_t STTorrentGetFileCount(STTorrentEngine* engine) {
    if (engine == nullptr) return ST_TORRENT_INVALID_ARGUMENT;
    std::lock_guard<std::mutex> lock(engine->mutex);
    try {
        if (!engine->handle.is_valid()) return invalidState();
        const auto info = engine->handle.torrent_file();
        return info ? info->num_files() : ST_TORRENT_NOT_READY;
    } catch (...) {
        return ST_TORRENT_ENGINE_ERROR;
    }
}

int32_t STTorrentGetFilePath(
    STTorrentEngine* engine,
    int32_t fileIndex,
    char* destination,
    size_t destinationCapacity
) {
    if (engine == nullptr || destination == nullptr || destinationCapacity == 0) {
        return ST_TORRENT_INVALID_ARGUMENT;
    }
    std::lock_guard<std::mutex> lock(engine->mutex);
    try {
        if (!engine->handle.is_valid()) return invalidState();
        const auto info = engine->handle.torrent_file();
        if (!info) return ST_TORRENT_NOT_READY;
        if (fileIndex < 0 || fileIndex >= info->num_files()) return ST_TORRENT_INVALID_ARGUMENT;

        const std::string path = info->files().file_path(lt::file_index_t(fileIndex));
        if (path.size() + 1 > destinationCapacity) return ST_TORRENT_BUFFER_TOO_SMALL;
        std::memcpy(destination, path.c_str(), path.size() + 1);
        return ST_TORRENT_OK;
    } catch (...) {
        return ST_TORRENT_ENGINE_ERROR;
    }
}

int64_t STTorrentGetFileSize(STTorrentEngine* engine, int32_t fileIndex) {
    if (engine == nullptr) return ST_TORRENT_INVALID_ARGUMENT;
    std::lock_guard<std::mutex> lock(engine->mutex);
    try {
        if (!engine->handle.is_valid()) return invalidState();
        const auto info = engine->handle.torrent_file();
        if (!info) return ST_TORRENT_NOT_READY;
        if (fileIndex < 0 || fileIndex >= info->num_files()) return ST_TORRENT_INVALID_ARGUMENT;
        return info->files().file_size(lt::file_index_t(fileIndex));
    } catch (...) {
        return ST_TORRENT_ENGINE_ERROR;
    }
}

int32_t STTorrentSelectFile(STTorrentEngine* engine, int32_t fileIndex) {
    if (engine == nullptr || fileIndex < 0) return ST_TORRENT_INVALID_ARGUMENT;
    std::lock_guard<std::mutex> lock(engine->mutex);
    try {
        if (!engine->handle.is_valid()) return invalidState();
        const auto info = engine->handle.torrent_file();
        if (!info) return ST_TORRENT_NOT_READY;
        if (fileIndex >= info->num_files()) return ST_TORRENT_INVALID_ARGUMENT;

        std::vector<lt::download_priority_t> priorities(
            static_cast<size_t>(info->num_files()), lt::dont_download
        );
        priorities[static_cast<size_t>(fileIndex)] = lt::default_priority;
        engine->handle.prioritize_files(priorities);
        return ST_TORRENT_OK;
    } catch (...) {
        return ST_TORRENT_ENGINE_ERROR;
    }
}

int64_t STTorrentGetFileOffset(STTorrentEngine* engine, int32_t fileIndex) {
    if (engine == nullptr) return ST_TORRENT_INVALID_ARGUMENT;
    std::lock_guard<std::mutex> lock(engine->mutex);
    try {
        if (!engine->handle.is_valid()) return invalidState();
        const auto info = engine->handle.torrent_file();
        if (!info) return ST_TORRENT_NOT_READY;
        if (fileIndex < 0 || fileIndex >= info->num_files()) return ST_TORRENT_INVALID_ARGUMENT;
        return static_cast<int64_t>(info->files().file_offset(lt::file_index_t(fileIndex)));
    } catch (...) {
        return ST_TORRENT_ENGINE_ERROR;
    }
}

int32_t STTorrentMapFileRange(
    STTorrentEngine* engine,
    int32_t fileIndex,
    int64_t fileOffset,
    int64_t length,
    int32_t* firstPiece,
    int32_t* lastPiece
) {
    if (engine == nullptr || firstPiece == nullptr || lastPiece == nullptr ||
        fileIndex < 0 || fileOffset < 0 || length <= 0 ||
        length > std::numeric_limits<int>::max()) {
        return ST_TORRENT_INVALID_ARGUMENT;
    }

    std::lock_guard<std::mutex> lock(engine->mutex);
    try {
        if (!engine->handle.is_valid()) return invalidState();
        const auto info = engine->handle.torrent_file();
        if (!info) return ST_TORRENT_NOT_READY;
        if (fileIndex >= info->num_files()) return ST_TORRENT_INVALID_ARGUMENT;

        const auto size = info->files().file_size(lt::file_index_t(fileIndex));
        if (fileOffset > size || length > size - fileOffset) return ST_TORRENT_INVALID_ARGUMENT;

        const auto first = info->map_file(lt::file_index_t(fileIndex), fileOffset, 1);
        const auto last = info->map_file(
            lt::file_index_t(fileIndex), fileOffset + length - 1, 1
        );
        *firstPiece = static_cast<int32_t>(first.piece);
        *lastPiece = static_cast<int32_t>(last.piece);
        return ST_TORRENT_OK;
    } catch (...) {
        return ST_TORRENT_ENGINE_ERROR;
    }
}

int32_t STTorrentPrioritizePieces(
    STTorrentEngine* engine,
    int32_t firstPiece,
    int32_t lastPiece,
    int32_t deadlineStepMilliseconds
) {
    if (engine == nullptr || firstPiece < 0 || lastPiece < firstPiece ||
        lastPiece - firstPiece > 63 || deadlineStepMilliseconds < 0) {
        return ST_TORRENT_INVALID_ARGUMENT;
    }

    std::lock_guard<std::mutex> lock(engine->mutex);
    try {
        if (!engine->handle.is_valid()) return invalidState();
        const auto info = engine->handle.torrent_file();
        if (!info) return ST_TORRENT_NOT_READY;
        if (lastPiece >= info->num_pieces()) return ST_TORRENT_INVALID_ARGUMENT;

        for (int32_t piece = firstPiece; piece <= lastPiece; ++piece) {
            const int64_t delay = int64_t(piece - firstPiece) * deadlineStepMilliseconds;
            const int deadline = static_cast<int>(
                std::min<int64_t>(delay, std::numeric_limits<int>::max())
            );
            engine->handle.set_piece_deadline(lt::piece_index_t(piece), deadline);
        }
        return ST_TORRENT_OK;
    } catch (...) {
        return ST_TORRENT_ENGINE_ERROR;
    }
}

int32_t STTorrentReadPiece(
    STTorrentEngine* engine,
    int32_t pieceIndex,
    uint32_t timeoutMilliseconds,
    uint8_t* destination,
    size_t destinationCapacity,
    size_t* bytesRead
) {
    if (engine == nullptr || pieceIndex < 0 || destination == nullptr || bytesRead == nullptr) {
        return ST_TORRENT_INVALID_ARGUMENT;
    }
    *bytesRead = 0;

    std::lock_guard<std::mutex> lock(engine->mutex);
    try {
        if (!engine->handle.is_valid()) return invalidState();
        const auto info = engine->handle.torrent_file();
        if (!info) return ST_TORRENT_NOT_READY;
        if (pieceIndex >= info->num_pieces()) return ST_TORRENT_INVALID_ARGUMENT;

        const auto until = std::chrono::steady_clock::now()
            + std::chrono::milliseconds(timeoutMilliseconds);

        while (!engine->handle.have_piece(lt::piece_index_t(pieceIndex))) {
            if (std::chrono::steady_clock::now() >= until) return ST_TORRENT_TIMEOUT;
            engine->handle.set_piece_deadline(lt::piece_index_t(pieceIndex), 0);
            engine->session.wait_for_alert(std::chrono::milliseconds(100));
            std::vector<lt::alert*> alerts;
            engine->session.pop_alerts(&alerts);
        }

        engine->handle.read_piece(lt::piece_index_t(pieceIndex));
        while (std::chrono::steady_clock::now() < until) {
            engine->session.wait_for_alert(std::chrono::milliseconds(100));
            std::vector<lt::alert*> alerts;
            engine->session.pop_alerts(&alerts);
            for (lt::alert* alert : alerts) {
                auto* pieceAlert = lt::alert_cast<lt::read_piece_alert>(alert);
                if (pieceAlert == nullptr ||
                    static_cast<int32_t>(pieceAlert->piece) != pieceIndex) {
                    continue;
                }
                if (pieceAlert->error) return ST_TORRENT_ENGINE_ERROR;
                if (pieceAlert->size < 0) return ST_TORRENT_ENGINE_ERROR;
                const size_t required = static_cast<size_t>(pieceAlert->size);
                *bytesRead = required;
                if (required > destinationCapacity) return ST_TORRENT_BUFFER_TOO_SMALL;
                if (required > 0) {
                    std::memcpy(destination, pieceAlert->buffer.get(), required);
                }
                return ST_TORRENT_OK;
            }
        }
        return ST_TORRENT_TIMEOUT;
    } catch (...) {
        return ST_TORRENT_ENGINE_ERROR;
    }
}

} // extern "C"
