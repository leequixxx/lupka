use std::fs;

use super::super::tests::{TestDirectory, entry, rich_entry};
use super::*;

#[test]
fn preserves_all_fields_with_standard_escaping() {
    let directory = TestDirectory::new();
    let path = directory.join("nested/Backlog.csv");
    let sink = CsvSink::new(&path);
    let entry = rich_entry();

    assert_eq!(sink.add(&entry), Ok(AddOutcome::Added));

    assert_eq!(
        fs::read_to_string(path).expect("read CSV"),
        r#"lemma,translation,pos,note,context,source,date,image
"Targeted, ""quoted""","цель, ""точная""
вторая строка","noun, verb","A ""quoted"" note","left, target
right","Test ""Game""",2026-12-02T12:00:00Z,Images/target.png
"#
    );
}

#[test]
fn deduplicates_quoted_multiline_records_before_writing() {
    let directory = TestDirectory::new();
    let path = directory.join("Backlog.csv");
    let sink = CsvSink::new(&path);
    let entry = rich_entry();
    assert_eq!(sink.add(&entry), Ok(AddOutcome::Added));
    let original = fs::read_to_string(&path).expect("read CSV");

    assert_eq!(sink.contains("targeted, \"QUOTED\""), Ok(true));
    assert_eq!(sink.contains("other"), Ok(false));
    assert_eq!(sink.add(&entry), Ok(AddOutcome::Duplicate));
    assert_eq!(fs::read_to_string(path).expect("read CSV"), original);
}

#[test]
fn rejects_malformed_input() {
    let directory = TestDirectory::new();
    let path = directory.join("Backlog.csv");
    fs::write(&path, "\"unterminated").expect("seed malformed CSV");
    let sink = CsvSink::new(&path);

    assert!(matches!(
        sink.contains("target"),
        Err(SinkError::InvalidData(_))
    ));
    assert!(matches!(
        sink.add(&entry(None)),
        Err(SinkError::InvalidData(_))
    ));
}
