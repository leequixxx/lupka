use std::io::{BufReader, Bytes, Read, Write};
use std::iter::Peekable;
use std::mem::take;
use std::path::{Path, PathBuf};

#[cfg(test)]
mod tests;

use super::{
    AddOutcome, LookupEntry, Sink, SinkError, file_is_blank, lemma_matches, open, open_append,
    validate_entry,
};

const HEADER: [&str; 8] = [
    "lemma",
    "translation",
    "pos",
    "note",
    "context",
    "source",
    "date",
    "image",
];

pub struct CsvSink {
    path: PathBuf,
}

impl CsvSink {
    pub fn new(path: impl Into<PathBuf>) -> Self {
        Self { path: path.into() }
    }
}

impl Sink for CsvSink {
    fn contains(&self, lemma: &str) -> Result<bool, SinkError> {
        if lemma.trim().is_empty() {
            return Ok(false);
        }
        let Some(file) = open(&self.path)? else {
            return Ok(false);
        };
        let records = CsvFirstFields::new(file, &self.path);
        let mut first_record = true;
        for record in records {
            let candidate = record?;
            if first_record && candidate == HEADER[0] {
                first_record = false;
                continue;
            }
            first_record = false;
            if lemma_matches(&candidate, lemma) {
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

        let needs_header = file_is_blank(&self.path)?;
        let mut file = open_append(&self.path)?;
        if needs_header {
            write_record(&mut file, &HEADER)
                .map_err(|error| super::write_error(&self.path, error))?;
        }
        let image_path = entry.image_path.as_deref().unwrap_or_default();
        let record = [
            entry.lemma.as_str(),
            entry.translation.as_str(),
            entry.part_of_speech.as_str(),
            entry.note.as_str(),
            entry.context.as_str(),
            entry.source_app.as_str(),
            entry.timestamp.as_str(),
            image_path,
        ];
        write_record(&mut file, &record).map_err(|error| super::write_error(&self.path, error))?;
        Ok(AddOutcome::Added)
    }
}

#[uniffi::export]
pub fn csv_sink_contains(path: String, lemma: String) -> Result<bool, SinkError> {
    CsvSink::new(path).contains(&lemma)
}

#[uniffi::export]
pub fn csv_sink_add(path: String, entry: LookupEntry) -> Result<AddOutcome, SinkError> {
    CsvSink::new(path).add(&entry)
}

fn write_record(writer: &mut impl Write, record: &[&str]) -> std::io::Result<()> {
    let record = record
        .iter()
        .map(|field| escape_field(field))
        .collect::<Vec<_>>()
        .join(",");
    writeln!(writer, "{record}")
}

fn escape_field(field: &str) -> String {
    if field
        .chars()
        .any(|character| matches!(character, ',' | '"' | '\n' | '\r'))
    {
        format!("\"{}\"", field.replace('"', "\"\""))
    } else {
        field.to_owned()
    }
}

struct CsvFirstFields<R: Read> {
    bytes: Peekable<Bytes<BufReader<R>>>,
    path: PathBuf,
}

impl<R: Read> CsvFirstFields<R> {
    fn new(reader: R, path: &Path) -> Self {
        Self {
            bytes: BufReader::new(reader).bytes().peekable(),
            path: path.to_owned(),
        }
    }

    fn finish_record(
        &self,
        first_field: &mut Vec<u8>,
        field: &mut Vec<u8>,
        field_index: usize,
    ) -> Result<String, SinkError> {
        if field_index == 0 {
            *first_field = take(field);
        }
        String::from_utf8(take(first_field))
            .map_err(|_| invalid_csv("the lemma field is not valid UTF-8"))
    }
}

impl<R: Read> Iterator for CsvFirstFields<R> {
    type Item = Result<String, SinkError>;

    fn next(&mut self) -> Option<Self::Item> {
        let mut first_field = Vec::new();
        let mut field = Vec::new();
        let mut field_index = 0;
        let mut quoted = false;
        let mut after_quote = false;
        let mut has_input = false;

        loop {
            let Some(next) = self.bytes.next() else {
                if !has_input {
                    return None;
                }
                if quoted {
                    return Some(Err(invalid_csv("unclosed quoted field")));
                }
                return Some(self.finish_record(&mut first_field, &mut field, field_index));
            };
            let byte = match next.map_err(|error| super::read_error(&self.path, error)) {
                Ok(byte) => byte,
                Err(error) => return Some(Err(error)),
            };
            has_input = true;

            if quoted {
                if byte == b'"' {
                    if matches!(self.bytes.peek(), Some(Ok(b'"'))) {
                        self.bytes.next();
                        field.push(b'"');
                    } else {
                        quoted = false;
                        after_quote = true;
                    }
                } else {
                    field.push(byte);
                }
                continue;
            }

            if after_quote && !matches!(byte, b',' | b'\r' | b'\n') {
                return Some(Err(invalid_csv(
                    "unexpected character after a closing quote",
                )));
            }
            match byte {
                b'"' if !after_quote && field.is_empty() => quoted = true,
                b'"' if !after_quote => {
                    return Some(Err(invalid_csv("unexpected quote in an unquoted field")));
                }
                b',' => {
                    if field_index == 0 {
                        first_field = take(&mut field);
                    } else {
                        field.clear();
                    }
                    field_index += 1;
                    after_quote = false;
                }
                b'\r' | b'\n' => {
                    if byte == b'\r' && matches!(self.bytes.peek(), Some(Ok(b'\n'))) {
                        self.bytes.next();
                    }
                    return Some(self.finish_record(&mut first_field, &mut field, field_index));
                }
                _ => {
                    field.push(byte);
                    after_quote = false;
                }
            }
        }
    }
}

fn invalid_csv(message: &str) -> SinkError {
    SinkError::InvalidData(format!("CSV: {message}"))
}
