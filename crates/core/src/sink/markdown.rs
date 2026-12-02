use std::io::{BufRead, BufReader, Write};
use std::path::PathBuf;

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
            let line = line.map_err(|error| super::io_error(&self.path, error))?;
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

        let image_indicator = entry
            .image_path
            .as_deref()
            .filter(|path| !path.trim().is_empty())
            .map(|_| " 📷")
            .unwrap_or_default();
        let mut file = open_append(&self.path)?;
        writeln!(
            file,
            "{} :: {}{}",
            single_line(&entry.lemma),
            single_line(&entry.translation),
            image_indicator
        )
        .map_err(|error| super::io_error(&self.path, error))?;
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
