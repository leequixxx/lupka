use std::io::Write;
use std::path::PathBuf;

use super::{
    AddOutcome, LookupEntry, Sink, SinkError, lemma_matches, open_append, read, single_line,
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
        Ok(read(&self.path)?.is_some_and(|contents| {
            contents.lines().any(|line| {
                let line = line.strip_suffix('\r').unwrap_or(line);
                lemma_matches(line, lemma)
            })
        }))
    }

    fn add(&self, entry: &LookupEntry) -> Result<AddOutcome, SinkError> {
        validate_entry(entry, &self.path)?;
        let contents = read(&self.path)?.unwrap_or_default();
        if contents.lines().any(|line| {
            let line = line.strip_suffix('\r').unwrap_or(line);
            lemma_matches(line, &entry.lemma)
        }) {
            return Ok(AddOutcome::Duplicate);
        }

        let image_indicator = entry
            .image_path
            .as_deref()
            .filter(|path| !path.trim().is_empty())
            .map(|_| " 📷")
            .unwrap_or_default();
        let mut file = open_append(&self.path, &contents)?;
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
