use std::fmt::Write as _;
use std::io::{BufRead, BufReader, Write};
use std::path::{Component, Path, PathBuf};

#[cfg(test)]
mod tests;

use super::{
    AddOutcome, LookupEntry, Sink, SinkError, lemma_matches, open, open_append, single_line,
    validate_entry,
};

pub struct MarkdownSink {
    path: PathBuf,
}

impl MarkdownSink {
    pub fn new(path: impl Into<PathBuf>) -> Self {
        Self { path: path.into() }
    }
}

impl Sink for MarkdownSink {
    fn contains(&self, lemma: &str) -> Result<bool, SinkError> {
        if lemma.trim().is_empty() {
            return Ok(false);
        }
        let Some(file) = open(&self.path)? else {
            return Ok(false);
        };
        for line in BufReader::new(file).lines() {
            let line = line.map_err(|error| super::read_text_error(&self.path, error))?;
            if lemma_matches(&line, lemma) {
                return Ok(true);
            }
        }
        Ok(false)
    }

    fn add(&self, entry: &LookupEntry) -> Result<AddOutcome, SinkError> {
        validate_entry(entry, &self.path)?;
        if self.contains(&entry.lemma)? {
            return Ok(AddOutcome::Duplicate);
        }

        let image_suffix = entry
            .image_path
            .as_deref()
            .filter(|path| !path.trim().is_empty())
            .map(|path| {
                let relative_path = relative_image_path(&self.path, Path::new(path));
                format!(" 📷 [image]({})", markdown_destination(&relative_path))
            })
            .unwrap_or_default();
        let mut file = open_append(&self.path)?;
        writeln!(
            file,
            "{} :: {}{}",
            single_line(&entry.lemma),
            single_line(&entry.translation),
            image_suffix
        )
        .map_err(|error| super::write_error(&self.path, error))?;
        Ok(AddOutcome::Added)
    }
}

fn relative_image_path(backlog_path: &Path, image_path: &Path) -> PathBuf {
    if !image_path.is_absolute() {
        return image_path.to_owned();
    }
    let Some(backlog_directory) = backlog_path.parent().filter(|path| path.is_absolute()) else {
        return image_path.to_owned();
    };
    let base = backlog_directory.components().collect::<Vec<_>>();
    let image = image_path.components().collect::<Vec<_>>();
    let common = base
        .iter()
        .zip(&image)
        .take_while(|(left, right)| left == right)
        .count();
    if common == 0 {
        return image_path.to_owned();
    }

    let mut relative = PathBuf::new();
    for component in &base[common..] {
        if matches!(component, Component::Normal(_)) {
            relative.push("..");
        }
    }
    for component in &image[common..] {
        relative.push(component.as_os_str());
    }
    relative
}

fn markdown_destination(path: &Path) -> String {
    let path = path.to_string_lossy().replace('\\', "/");
    let mut destination = String::new();
    for byte in path.bytes() {
        if byte.is_ascii_alphanumeric() || matches!(byte, b'-' | b'.' | b'_' | b'~' | b'/') {
            destination.push(char::from(byte));
        } else {
            write!(destination, "%{byte:02X}").expect("write Markdown path escape");
        }
    }
    destination
}

#[uniffi::export]
pub fn markdown_sink_contains(path: String, lemma: String) -> Result<bool, SinkError> {
    MarkdownSink::new(path).contains(&lemma)
}

#[uniffi::export]
pub fn markdown_sink_add(path: String, entry: LookupEntry) -> Result<AddOutcome, SinkError> {
    MarkdownSink::new(path).add(&entry)
}
