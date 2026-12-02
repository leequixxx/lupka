use std::io::Write;
use std::path::PathBuf;

use super::{
    AddOutcome, LookupEntry, Sink, SinkError, lemma_matches, open_append, read, validate_entry,
};

pub struct JsonlSink {
    path: PathBuf,
}

impl JsonlSink {
    pub fn new(path: impl Into<PathBuf>) -> Self {
        Self { path: path.into() }
    }

    fn entries(&self) -> Result<Vec<LookupEntry>, SinkError> {
        let Some(contents) = read(&self.path)? else {
            return Ok(Vec::new());
        };
        contents
            .lines()
            .enumerate()
            .filter(|(_, line)| !line.trim().is_empty())
            .map(|(index, line)| {
                serde_json::from_str(line).map_err(|error| {
                    SinkError::InvalidData(format!(
                        "JSONL: invalid lookup entry on line {}: {error}",
                        index + 1
                    ))
                })
            })
            .collect()
    }
}

impl Sink for JsonlSink {
    fn contains(&self, lemma: &str) -> Result<bool, SinkError> {
        if lemma.trim().is_empty() {
            return Ok(false);
        }
        Ok(self
            .entries()?
            .iter()
            .any(|entry| lemma_matches(&entry.lemma, lemma)))
    }

    fn add(&self, entry: &LookupEntry) -> Result<AddOutcome, SinkError> {
        validate_entry(entry, &self.path)?;
        if self
            .entries()?
            .iter()
            .any(|candidate| lemma_matches(&candidate.lemma, &entry.lemma))
        {
            return Ok(AddOutcome::Duplicate);
        }

        let contents = read(&self.path)?.unwrap_or_default();
        let encoded = serde_json::to_string(entry).map_err(|error| {
            SinkError::InvalidData(format!("JSONL: could not serialize lookup entry: {error}"))
        })?;
        let mut file = open_append(&self.path, &contents)?;
        writeln!(file, "{encoded}").map_err(|error| super::io_error(&self.path, error))?;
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
