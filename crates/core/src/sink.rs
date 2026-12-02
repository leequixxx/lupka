use std::fmt;
use std::fs::{self, OpenOptions};
use std::io::Write;
use std::path::{Path, PathBuf};

#[cfg(test)]
mod tests;

#[derive(Debug, Clone, Eq, PartialEq, uniffi::Record)]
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
    Io(String),
}

impl fmt::Display for SinkError {
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::InvalidEntry(message) => write!(formatter, "Invalid lookup entry: {message}"),
            Self::Io(message) => write!(formatter, "Backlog storage failed: {message}"),
        }
    }
}

impl std::error::Error for SinkError {}

pub trait Sink {
    fn contains(&self, lemma: &str) -> Result<bool, SinkError>;
    fn add(&self, entry: &LookupEntry) -> Result<AddOutcome, SinkError>;
}

pub struct MarkdownSink {
    path: PathBuf,
}

impl MarkdownSink {
    pub fn new(path: impl Into<PathBuf>) -> Self {
        Self { path: path.into() }
    }

    fn read(&self) -> Result<Option<String>, SinkError> {
        match fs::read_to_string(&self.path) {
            Ok(contents) => Ok(Some(contents)),
            Err(error) if error.kind() == std::io::ErrorKind::NotFound => Ok(None),
            Err(error) => Err(io_error(&self.path, error)),
        }
    }
}

impl Sink for MarkdownSink {
    fn contains(&self, lemma: &str) -> Result<bool, SinkError> {
        let lemma = lemma.trim();
        if lemma.is_empty() {
            return Ok(false);
        }
        Ok(self
            .read()?
            .is_some_and(|contents| contains_lemma(&contents, lemma)))
    }

    fn add(&self, entry: &LookupEntry) -> Result<AddOutcome, SinkError> {
        let lemma = single_line(&entry.lemma);
        if lemma.is_empty() {
            return Err(SinkError::InvalidEntry(
                "lemma must not be empty".to_owned(),
            ));
        }
        if self.path.as_os_str().is_empty() {
            return Err(SinkError::InvalidEntry(
                "backlog path must not be empty".to_owned(),
            ));
        }

        let contents = self.read()?.unwrap_or_default();
        if contains_lemma(&contents, &lemma) {
            return Ok(AddOutcome::Duplicate);
        }
        if let Some(parent) = self
            .path
            .parent()
            .filter(|parent| !parent.as_os_str().is_empty())
        {
            fs::create_dir_all(parent).map_err(|error| io_error(parent, error))?;
        }

        let mut file = OpenOptions::new()
            .create(true)
            .append(true)
            .open(&self.path)
            .map_err(|error| io_error(&self.path, error))?;
        if !contents.is_empty() && !contents.ends_with('\n') {
            file.write_all(b"\n")
                .map_err(|error| io_error(&self.path, error))?;
        }
        let image_indicator = entry
            .image_path
            .as_deref()
            .filter(|path| !path.trim().is_empty())
            .map(|_| " 📷")
            .unwrap_or_default();
        writeln!(
            file,
            "{} :: {}{}",
            lemma,
            single_line(&entry.translation),
            image_indicator
        )
        .map_err(|error| io_error(&self.path, error))?;
        Ok(AddOutcome::Added)
    }
}

#[uniffi::export]
pub fn markdown_sink_contains(path: String, lemma: String) -> Result<bool, SinkError> {
    MarkdownSink::new(path).contains(&lemma)
}

#[uniffi::export]
pub fn markdown_sink_add(path: String, entry: LookupEntry) -> Result<AddOutcome, SinkError> {
    MarkdownSink::new(path).add(&entry)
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

fn contains_lemma(contents: &str, lemma: &str) -> bool {
    let normalized_lemma = lemma.to_lowercase();
    contents.lines().any(|line| {
        line.strip_suffix('\r')
            .unwrap_or(line)
            .to_lowercase()
            .starts_with(&normalized_lemma)
    })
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
