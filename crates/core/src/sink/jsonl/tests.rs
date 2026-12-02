use std::fs;

use super::super::tests::{TestDirectory, entry, rich_entry};
use super::*;

#[test]
fn appends_one_complete_camel_case_object_per_line() {
    let directory = TestDirectory::new();
    let path = directory.join("nested/Backlog.jsonl");
    let sink = JsonlSink::new(&path);
    let first = rich_entry();
    let mut second = entry(None);
    second.lemma = "other".to_owned();

    assert_eq!(sink.add(&first), Ok(AddOutcome::Added));
    assert_eq!(sink.add(&second), Ok(AddOutcome::Added));

    let contents = fs::read_to_string(&path).expect("read JSONL");
    let lines = contents.lines().collect::<Vec<_>>();
    assert_eq!(lines.len(), 2);
    let decoded: Vec<LookupEntry> = lines
        .into_iter()
        .map(|line| serde_json::from_str(line).expect("decode JSONL entry"))
        .collect();
    assert_eq!(decoded, vec![first, second]);
    assert!(contents.contains("\"partOfSpeech\""));
    assert!(contents.contains("\"sourceApp\""));
    assert!(contents.contains("\"imagePath\""));
}

#[test]
fn deduplicates_without_appending() {
    let directory = TestDirectory::new();
    let path = directory.join("Backlog.jsonl");
    let sink = JsonlSink::new(&path);
    assert_eq!(sink.add(&rich_entry()), Ok(AddOutcome::Added));
    let original = fs::read_to_string(&path).expect("read JSONL");

    assert_eq!(sink.contains("target"), Ok(true));
    assert_eq!(sink.add(&rich_entry()), Ok(AddOutcome::Duplicate));
    assert_eq!(fs::read_to_string(path).expect("read JSONL"), original);
}
