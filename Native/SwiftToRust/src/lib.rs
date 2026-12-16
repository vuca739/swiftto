use enginefs::backend::{
    librqbit::{LibrqbitBackend, LibrqbitHandle},
    priorities::PlaybackIntent,
    TorrentBackend, TorrentHandle, TorrentSource,
};
use std::{
    ffi::{CStr, CString},
    os::raw::{c_char, c_int},
    path::PathBuf,
    ptr,
    sync::Arc,
    time::Duration,
};
use tokio::io::{AsyncReadExt, AsyncSeekExt};

pub struct STTorrentEngine {
    runtime: tokio::runtime::Runtime,
    backend: Arc<LibrqbitBackend>,
    handle: Option<LibrqbitHandle>,
}

#[repr(C)]
pub struct STTorrentFileInfo {
    pub size: u64,
}

fn default_trackers() -> Vec<String> {
    [
        "udp://tracker.opentrackr.org:1337/announce",
        "udp://tracker.openbittorrent.com:80/announce",
        "http://tracker.openbittorrent.com:80/announce",
        "udp://tracker.torrent.eu.org:451/announce",
        "udp://tracker.tiny-vps.com:6969/announce",
    ].iter().map(|value| (*value).to_owned()).collect()
}

fn c_string<'a>(value: *const c_char) -> anyhow::Result<&'a str> {
    if value.is_null() { anyhow::bail!("null string"); }
    Ok(unsafe { CStr::from_ptr(value) }.to_str()?)
}

#[no_mangle]
pub extern "C" fn STTorrentCreate(save_dir: *const c_char) -> *mut STTorrentEngine {
    let result = std::panic::catch_unwind(|| -> anyhow::Result<STTorrentEngine> {
        let path = PathBuf::from(c_string(save_dir)?);
        let runtime = tokio::runtime::Builder::new_multi_thread().worker_threads(2).enable_all().build()?;
        let (backend, _restored) = runtime.block_on(LibrqbitBackend::new(path))?;
        Ok(STTorrentEngine { runtime, backend: Arc::new(backend), handle: None })
    });
    match result {
        Ok(Ok(engine)) => Box::into_raw(Box::new(engine)),
        _ => ptr::null_mut(),
    }
}

#[no_mangle]
pub extern "C" fn STTorrentStartMagnet(engine: *mut STTorrentEngine, magnet: *const c_char) -> c_int {
    if engine.is_null() { return -1; }
    let result = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
        let e = unsafe { &mut *engine };
        let source = match c_string(magnet) { Ok(s) => TorrentSource::Url(s.to_owned()), Err(_) => return -2 };
        e.handle = None;
        match e.runtime.block_on(e.backend.add_torrent(source, default_trackers())) {
            Ok(handle) => { e.handle = Some(handle); 0 },
            Err(_) => -3,
        }
    }));
    result.unwrap_or(-4)
}

#[no_mangle]
pub extern "C" fn STTorrentStartTorrentFile(engine: *mut STTorrentEngine, path: *const c_char) -> c_int {
    if engine.is_null() { return -1; }
    let result = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
        let e = unsafe { &mut *engine };
        let path = match c_string(path) { Ok(s) => s, Err(_) => return -2 };
        let bytes = match std::fs::read(path) { Ok(b) => b, Err(_) => return -3 };
        e.handle = None;
        match e.runtime.block_on(e.backend.add_torrent(TorrentSource::Bytes(bytes), Vec::new())) {
            Ok(handle) => { e.handle = Some(handle); 0 },
            Err(_) => -4,
        }
    }));
    result.unwrap_or(-5)
}

#[no_mangle]
pub extern "C" fn STTorrentGetFileCount(engine: *mut STTorrentEngine) -> c_int {
    if engine.is_null() { return -1; }
    let e = unsafe { &mut *engine };
    let Some(handle) = e.handle.as_ref() else { return 0 };
    let count = e.runtime.block_on(handle.get_files()).len();
    count.min(c_int::MAX as usize) as c_int
}

#[no_mangle]
pub extern "C" fn STTorrentGetFileInfo(engine: *mut STTorrentEngine, index: c_int, name: *mut c_char, capacity: usize, size: *mut u64) -> c_int {
    if engine.is_null() || index < 0 || name.is_null() || capacity == 0 || size.is_null() { return -1; }
    let e = unsafe { &mut *engine };
    let Some(handle) = e.handle.as_ref() else { return -2 };
    let files = e.runtime.block_on(handle.get_files());
    let Some(file) = files.get(index as usize) else { return -3 };
    let Ok(cname) = CString::new(file.name.as_str()) else { return -4 };
    let bytes = cname.as_bytes_with_nul();
    if bytes.len() > capacity { return -5; }
    unsafe {
        ptr::copy_nonoverlapping(bytes.as_ptr(), name.cast::<u8>(), bytes.len());
        *size = file.length;
    }
    0
}

#[no_mangle]
pub extern "C" fn STTorrentReadAt(engine: *mut STTorrentEngine, index: c_int, offset: u64, output: *mut u8, length: usize) -> isize {
    if engine.is_null() || index < 0 || output.is_null() || length == 0 { return -1; }
    let e = unsafe { &mut *engine };
    let Some(handle) = e.handle.as_ref() else { return -2 };
    let result = e.runtime.block_on(async {
        let mut reader = handle.get_file_reader(index as usize, offset, 1, None, PlaybackIntent::DirectSeek).await?;
        reader.seek(std::io::SeekFrom::Start(offset)).await?;
        let buffer = unsafe { std::slice::from_raw_parts_mut(output, length) };
        reader.read_exact(buffer).await?;
        Ok::<usize, anyhow::Error>(length)
    });
    match result { Ok(n) => n as isize, Err(_) => -3 }
}

#[no_mangle]
pub extern "C" fn STTorrentStop(engine: *mut STTorrentEngine) {
    if engine.is_null() { return; }
    let e = unsafe { &mut *engine };
    e.handle = None;
}

#[no_mangle]
pub extern "C" fn STTorrentDestroy(engine: *mut STTorrentEngine) {
    if !engine.is_null() { unsafe { drop(Box::from_raw(engine)); } }
}
