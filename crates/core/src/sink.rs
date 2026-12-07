use std::fmt;
use std::fs::{self, File, OpenOptions};
use std::io::{BufReader, Read, Seek, SeekFrom, Write};
use std::path::Path;
use std::sync::atomic::{AtomicU64, Ordering};

use serde::{Deserialize, Serialize};
use sha2::{Digest, Sha256};

static NEXT_TEMP_FILE: AtomicU64 = AtomicU64::new(0);

mod csv;
mod json;
mod jsonl;
mod markdown;
#[cfg(test)]
mod tests;

pub use csv::{CsvSink, csv_sink_add, csv_sink_contains};
pub use json::{JsonSink, json_sink_add, json_sink_contains};
pub use jsonl::{JsonlSink, jsonl_sink_add, jsonl_sink_contains};
pub use markdown::{MarkdownSink, markdown_sink_add, markdown_sink_contains};

#[derive(Debug, Clone, Eq, PartialEq, Serialize, Deserialize, uniffi::Record)]
#[serde(rename_all = "camelCase")]
pub struct LookupEntry {
    pub lemma: String,
    pub translation: String,
    pub part_of_speech: String,
    pub note: String,
    pub context: String,
    pub source_app: String,
    pub image_path: Option<String>,
    pub timestamp: String,
}

#[derive(Debug, Clone, Copy, Eq, PartialEq, uniffi::Enum)]
pub enum AddOutcome {
    Added,
    Duplicate,
}

#[derive(Debug, Clone, Copy, Eq, PartialEq, uniffi::Enum)]
pub enum FileOperation {
    Read,
    Write,
    ReadWrite,
}

#[derive(Debug, Clone, Eq, PartialEq, uniffi::Error)]
pub enum SinkError {
    InvalidEntry(String),
    InvalidData(String),
    Io(String),
    FileAccess {
        path: String,
        os_code: Option<i32>,
        detail: String,
        operation: FileOperation,
    },
    InvalidEncoding {
        path: String,
    },
}

impl fmt::Display for SinkError {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::InvalidEntry(message) => write!(formatter, "Invalid lookup entry: {message}"),
            Self::InvalidData(message) => write!(formatter, "Invalid backlog data: {message}"),
            Self::Io(message) => write!(formatter, "Backlog storage failed: {message}"),
            Self::FileAccess { path, detail, .. } => {
                write!(formatter, "Backlog storage failed: {path}: {detail}")
            }
            Self::InvalidEncoding { path } => {
                write!(formatter, "Invalid backlog data: {path}: not valid UTF-8")
            }
        }
    }
}

impl std::error::Error for SinkError {}

pub trait Sink {
    fn contains(&self, lemma: &str) -> Result<bool, SinkError>;
    fn add(&self, entry: &LookupEntry) -> Result<AddOutcome, SinkError>;
}

#[uniffi::export]
pub fn image_path_for_lemma(images_dir: String, lemma: String) -> Result<String, SinkError> {
    if images_dir.trim().is_empty() {
        return Err(SinkError::InvalidEntry(
            "imagesDir must not be empty".to_owned(),
        ));
    }
    let lemma = single_line(&lemma);
    if lemma.is_empty() {
        return Err(SinkError::InvalidEntry(
            "lemma must not be empty".to_owned(),
        ));
    }
    let digest = Sha256::digest(lemma.to_lowercase().as_bytes());
    let filename = format!("{}-{digest:x}.png", sanitize_filename(&lemma));
    Ok(Path::new(&images_dir)
        .join(filename)
        .to_string_lossy()
        .into_owned())
}

fn validate_entry(entry: &LookupEntry, path: &Path) -> Result<(), SinkError> {
    if entry.lemma.trim().is_empty() {
        return Err(SinkError::InvalidEntry(
            "lemma must not be empty".to_owned(),
        ));
    }
    if path.as_os_str().is_empty() {
        return Err(SinkError::InvalidEntry(
            "backlog path must not be empty".to_owned(),
        ));
    }
    Ok(())
}

fn read(path: &Path) -> Result<Option<String>, SinkError> {
    match fs::read_to_string(path) {
        Ok(contents) => Ok(Some(contents)),
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => Ok(None),
        Err(error) => Err(read_text_error(path, error)),
    }
}

fn open(path: &Path) -> Result<Option<File>, SinkError> {
    match File::open(path) {
        Ok(file) => Ok(Some(file)),
        Err(error) if error.kind() == std::io::ErrorKind::NotFound => Ok(None),
        Err(error) => Err(read_error(path, error)),
    }
}

fn open_append(path: &Path) -> Result<File, SinkError> {
    create_parent(path)?;
    let mut file = OpenOptions::new()
        .read(true)
        .create(true)
        .append(true)
        .open(path)
        .map_err(|error| file_access_error(path, error, FileOperation::ReadWrite))?;
    if file
        .metadata()
        .map_err(|error| read_error(path, error))?
        .len()
        > 0
    {
        file.seek(SeekFrom::End(-1))
            .map_err(|error| read_error(path, error))?;
        let mut last_byte = [0];
        file.read_exact(&mut last_byte)
            .map_err(|error| read_error(path, error))?;
        if last_byte[0] != b'\n' {
            file.write_all(b"\n")
                .map_err(|error| write_error(path, error))?;
        }
    }
    Ok(file)
}

fn file_is_blank(path: &Path) -> Result<bool, SinkError> {
    let Some(file) = open(path)? else {
        return Ok(true);
    };
    for byte in BufReader::new(file).bytes() {
        let byte = byte.map_err(|error| read_error(path, error))?;
        if !byte.is_ascii_whitespace() {
            return Ok(false);
        }
    }
    Ok(true)
}

fn write(path: &Path, contents: &str) -> Result<(), SinkError> {
    create_parent(path)?;
    let filename = path.file_name().ok_or_else(|| {
        SinkError::InvalidEntry("backlog path must include a filename".to_owned())
    })?;
    let sequence = NEXT_TEMP_FILE.fetch_add(1, Ordering::Relaxed);
    let temporary_path = path.with_file_name(format!(
        ".{}.{}.{}.tmp",
        filename.to_string_lossy(),
        std::process::id(),
        sequence
    ));
    let original_permissions = fs::metadata(path)
        .ok()
        .map(|metadata| metadata.permissions());
    let result = (|| {
        let mut file = OpenOptions::new()
            .write(true)
            .create_new(true)
            .open(&temporary_path)
            .map_err(|error| write_error(&temporary_path, error))?;
        file.write_all(contents.as_bytes())
            .map_err(|error| write_error(&temporary_path, error))?;
        file.sync_all()
            .map_err(|error| write_error(&temporary_path, error))?;
        if let Some(permissions) = original_permissions {
            fs::set_permissions(&temporary_path, permissions)
                .map_err(|error| write_error(&temporary_path, error))?;
        }
        drop(file);
        fs::rename(&temporary_path, path).map_err(|error| write_error(path, error))?;
        Ok(())
    })();
    if result.is_err() {
        let _ = fs::remove_file(&temporary_path);
    }
    result
}

fn create_parent(path: &Path) -> Result<(), SinkError> {
    if let Some(parent) = path
        .parent()
        .filter(|parent| !parent.as_os_str().is_empty())
    {
        fs::create_dir_all(parent).map_err(|error| write_error(parent, error))?;
    }
    Ok(())
}

fn lemma_matches(candidate: &str, lemma: &str) -> bool {
    candidate
        .trim()
        .to_lowercase()
        .starts_with(&lemma.trim().to_lowercase())
}

fn single_line(value: &str) -> String {
    value.split_whitespace().collect::<Vec<_>>().join(" ")
}

fn sanitize_filename(lemma: &str) -> String {
    let mut filename = String::new();
    let mut pending_separator = false;
    for character in lemma.to_lowercase().chars().take(40) {
        if character.is_alphanumeric() {
            if pending_separator && !filename.is_empty() {
                filename.push('-');
            }
            filename.push(character);
            pending_separator = false;
        } else {
            pending_separator = true;
        }
    }
    if filename.is_empty() {
        "entry".to_owned()
    } else {
        filename
    }
}

fn read_text_error(path: &Path, error: std::io::Error) -> SinkError {
    if error.kind() == std::io::ErrorKind::InvalidData {
        return SinkError::InvalidEncoding {
            path: path.to_string_lossy().into_owned(),
        };
    }
    read_error(path, error)
}

fn read_error(path: &Path, error: std::io::Error) -> SinkError {
    file_access_error(path, error, FileOperation::Read)
}

fn write_error(path: &Path, error: std::io::Error) -> SinkError {
    file_access_error(path, error, FileOperation::Write)
}

fn file_access_error(path: &Path, error: std::io::Error, operation: FileOperation) -> SinkError {
    SinkError::FileAccess {
        path: path.to_string_lossy().into_owned(),
        os_code: error.raw_os_error(),
        detail: error.to_string(),
        operation,
    }
}
