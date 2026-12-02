use std::fs;

use super::super::tests::{TestDirectory, entry, rich_entry};
use super::*;

#[test]
fn preserves_complete_entries_in_a_camel_case_array() {
    let directory = TestDirectory::new();
    let path = directory.join("nested/Backlog.json");
    let sink = JsonSink::new(&path);
    let first = rich_entry();
    let mut second = entry(None);
    second.lemma = "other".to_owned();

    assert_eq!(sink.add(&first), Ok(AddOutcome::Added));
    assert_eq!(sink.add(&second), Ok(AddOutcome::Added));

    let contents = fs::read_to_string(&path).expect("read JSON");
    let entries: Vec<LookupEntry> = serde_json::from_str(&contents).expect("decode JSON");
    assert_eq!(entries, vec![first, second]);
    assert!(contents.contains("\"partOfSpeech\""));
    assert!(contents.contains("\"sourceApp\""));
    assert!(contents.contains("\"imagePath\""));
    let filenames = fs::read_dir(path.parent().expect("JSON parent directory"))
        .expect("list JSON directory")
        .map(|entry| {
            entry
                .expect("read JSON directory entry")
                .file_name()
                .to_string_lossy()
                .into_owned()
        })
        .collect::<Vec<_>>();
    assert_eq!(filenames, vec!["Backlog.json"]);
}

#[test]
fn deduplicates_without_rewriting_the_array() {
    let directory = TestDirectory::new();
    let path = directory.join("Backlog.json");
    let sink = JsonSink::new(&path);
    assert_eq!(sink.add(&rich_entry()), Ok(AddOutcome::Added));
    let original = fs::read_to_string(&path).expect("read JSON");

    assert_eq!(sink.contains("target"), Ok(true));
    assert_eq!(sink.add(&rich_entry()), Ok(AddOutcome::Duplicate));
    assert_eq!(fs::read_to_string(path).expect("read JSON"), original);
}

#[test]
fn rejects_data_that_is_not_an_entry_array() {
    let directory = TestDirectory::new();
    let path = directory.join("Backlog.json");
    fs::write(&path, "{\"lemma\":\"target\"}").expect("seed malformed JSON");
    let sink = JsonSink::new(&path);

    assert!(matches!(
        sink.contains("target"),
        Err(SinkError::InvalidData(_))
    ));
    assert!(matches!(
        sink.add(&entry(None)),
        Err(SinkError::InvalidData(_))
    ));
}
