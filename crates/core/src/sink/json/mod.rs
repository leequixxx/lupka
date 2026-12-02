use std::path::PathBuf;

#[cfg(test)]
mod tests;

use super::{AddOutcome, LookupEntry, Sink, SinkError, lemma_matches, read, validate_entry, write};

pub struct JsonSink {
    path: PathBuf,
}

impl JsonSink {
    pub fn new(path: impl Into<PathBuf>) -> Self {
        Self { path: path.into() }
    }

    fn entries(&self) -> Result<Vec<LookupEntry>, SinkError> {
        let Some(contents) = read(&self.path)? else {
            return Ok(Vec::new());
        };
        if contents.trim().is_empty() {
            return Ok(Vec::new());
        }
        serde_json::from_str(&contents).map_err(|error| {
            SinkError::InvalidData(format!(
                "JSON: expected an array of lookup entries: {error}"
            ))
        })
    }
}

impl Sink for JsonSink {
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
        let mut entries = self.entries()?;
        if entries
            .iter()
            .any(|candidate| lemma_matches(&candidate.lemma, &entry.lemma))
        {
            return Ok(AddOutcome::Duplicate);
        }

        entries.push(entry.clone());
        let mut contents = serde_json::to_string_pretty(&entries).map_err(|error| {
            SinkError::InvalidData(format!("JSON: could not serialize lookup entries: {error}"))
        })?;
        contents.push('\n');
        write(&self.path, &contents)?;
        Ok(AddOutcome::Added)
    }
}

#[uniffi::export]
pub fn json_sink_contains(path: String, lemma: String) -> Result<bool, SinkError> {
    JsonSink::new(path).contains(&lemma)
}

#[uniffi::export]
pub fn json_sink_add(path: String, entry: LookupEntry) -> Result<AddOutcome, SinkError> {
    JsonSink::new(path).add(&entry)
}
