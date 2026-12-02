use std::fmt;
use std::fs::{self, File, OpenOptions};
use std::io::Write;
use std::path::Path;

use serde::{Deserialize, Serialize};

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

#[derive(Debug, Clone, Eq, PartialEq, uniffi::Error)]
pub enum SinkError {
    InvalidEntry(String),
    InvalidData(String),
    Io(String),
}

impl fmt::Display for SinkError {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::InvalidEntry(message) => write!(formatter, "Invalid lookup entry: {message}"),
            Self::InvalidData(message) => write!(formatter, "Invalid backlog data: {message}"),
            Self::Io(message) => write!(formatter, "Backlog storage failed: {message}"),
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
    let filename = format!("{}.png", sanitize_filename(&lemma));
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
        Err(error) => Err(io_error(path, error)),
    }
}

fn open_append(path: &Path, existing_contents: &str) -> Result<File, SinkError> {
    create_parent(path)?;
    let mut file = OpenOptions::new()
        .create(true)
        .append(true)
        .open(path)
        .map_err(|error| io_error(path, error))?;
    if !existing_contents.is_empty() && !existing_contents.ends_with('\n') {
        file.write_all(b"\n")
            .map_err(|error| io_error(path, error))?;
    }
    Ok(file)
}

fn write(path: &Path, contents: &str) -> Result<(), SinkError> {
    create_parent(path)?;
    fs::write(path, contents).map_err(|error| io_error(path, error))
}

fn create_parent(path: &Path) -> Result<(), SinkError> {
    if let Some(parent) = path
        .parent()
        .filter(|parent| !parent.as_os_str().is_empty())
    {
        fs::create_dir_all(parent).map_err(|error| io_error(parent, error))?;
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
    for character in lemma.to_lowercase().chars().take(80) {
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

fn io_error(path: &Path, error: std::io::Error) -> SinkError {
    SinkError::Io(format!("{}: {error}", path.display()))
}
