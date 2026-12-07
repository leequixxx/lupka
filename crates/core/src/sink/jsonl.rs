use std::io::{BufRead, BufReader, Write};
use std::path::PathBuf;

#[cfg(test)]
mod tests;

use super::{
    AddOutcome, LookupEntry, Sink, SinkError, lemma_matches, open, open_append, validate_entry,
};

pub struct JsonlSink {
    path: PathBuf,
}

impl JsonlSink {
    pub fn new(path: impl Into<PathBuf>) -> Self {
        Self { path: path.into() }
    }
}

impl Sink for JsonlSink {
    fn contains(&self, lemma: &str) -> Result<bool, SinkError> {
        if lemma.trim().is_empty() {
            return Ok(false);
        }
        let Some(file) = open(&self.path)? else {
            return Ok(false);
        };
        for (index, line) in BufReader::new(file).lines().enumerate() {
            let line = line.map_err(|error| super::read_text_error(&self.path, error))?;
            if line.trim().is_empty() {
                continue;
            }
            let entry: LookupEntry = serde_json::from_str(&line).map_err(|error| {
                SinkError::InvalidData(format!(
                    "JSONL: invalid lookup entry on line {}: {error}",
                    index + 1
                ))
            })?;
            if lemma_matches(&entry.lemma, lemma) {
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
        let encoded = serde_json::to_string(entry).map_err(|error| {
            SinkError::InvalidData(format!("JSONL: could not serialize lookup entry: {error}"))
        })?;
        let mut file = open_append(&self.path)?;
        writeln!(file, "{encoded}").map_err(|error| super::write_error(&self.path, error))?;
        Ok(AddOutcome::Added)
    }
}

#[uniffi::export]
pub fn jsonl_sink_contains(path: String, lemma: String) -> Result<bool, SinkError> {
    JsonlSink::new(path).contains(&lemma)
}

#[uniffi::export]
pub fn jsonl_sink_add(path: String, entry: LookupEntry) -> Result<AddOutcome, SinkError> {
    JsonlSink::new(path).add(&entry)
}
