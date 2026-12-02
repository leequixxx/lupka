use std::io::Write;
use std::mem::take;
use std::path::PathBuf;

use super::{
    AddOutcome, LookupEntry, Sink, SinkError, lemma_matches, open_append, read, validate_entry,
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
        Ok(read(&self.path)?
            .map(|contents| contains_in_contents(&contents, lemma))
            .transpose()?
            .unwrap_or(false))
    }

    fn add(&self, entry: &LookupEntry) -> Result<AddOutcome, SinkError> {
        validate_entry(entry, &self.path)?;
        let contents = read(&self.path)?.unwrap_or_default();
        if contains_in_contents(&contents, &entry.lemma)? {
            return Ok(AddOutcome::Duplicate);
        }

        let mut file = open_append(&self.path, &contents)?;
        if contents.trim().is_empty() {
            write_record(&mut file, &HEADER).map_err(|error| super::io_error(&self.path, error))?;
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
        write_record(&mut file, &record).map_err(|error| super::io_error(&self.path, error))?;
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

fn contains_in_contents(contents: &str, lemma: &str) -> Result<bool, SinkError> {
    if contents.is_empty() {
        return Ok(false);
    }
    let records = parse_csv(contents)?;
    let first_entry = usize::from(records.first().is_some_and(|record| {
        record.len() == HEADER.len()
            && record
                .iter()
                .map(String::as_str)
                .zip(HEADER)
                .all(|(actual, expected)| actual == expected)
    }));
    Ok(records
        .iter()
        .skip(first_entry)
        .filter_map(|record| record.first())
        .any(|candidate| lemma_matches(candidate, lemma)))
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

fn parse_csv(contents: &str) -> Result<Vec<Vec<String>>, SinkError> {
    let mut records = Vec::new();
    let mut record = Vec::new();
    let mut field = String::new();
    let mut characters = contents.chars().peekable();
    let mut quoted = false;
    let mut after_quote = false;

    while let Some(character) = characters.next() {
        if quoted {
            if character == '"' {
                if characters.peek() == Some(&'"') {
                    characters.next();
                    field.push('"');
                } else {
                    quoted = false;
                    after_quote = true;
                }
            } else {
                field.push(character);
            }
            continue;
        }

        if after_quote && !matches!(character, ',' | '\r' | '\n') {
            return Err(invalid_csv("unexpected character after a closing quote"));
        }
        match character {
            '"' if !after_quote && field.is_empty() => quoted = true,
            '"' if !after_quote => {
                return Err(invalid_csv("unexpected quote in an unquoted field"));
            }
            ',' => {
                record.push(take(&mut field));
                after_quote = false;
            }
            '\r' | '\n' => {
                if character == '\r' && characters.peek() == Some(&'\n') {
                    characters.next();
                }
                record.push(take(&mut field));
                records.push(take(&mut record));
                after_quote = false;
            }
            _ => {
                field.push(character);
                after_quote = false;
            }
        }
    }

    if quoted {
        return Err(invalid_csv("unclosed quoted field"));
    }
    if after_quote || !field.is_empty() || !record.is_empty() {
        record.push(field);
        records.push(record);
    }
    Ok(records)
}

fn invalid_csv(message: &str) -> SinkError {
    SinkError::InvalidData(format!("CSV: {message}"))
}
