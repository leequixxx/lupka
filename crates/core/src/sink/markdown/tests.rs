use std::fs;

use super::super::tests::{TestDirectory, entry};
use super::*;

#[test]
fn appends_the_expected_entry_and_creates_parent_directories() {
    let directory = TestDirectory::new();
    let path = directory.join("nested/Backlog.md");
    let sink = MarkdownSink::new(&path);

    assert_eq!(
        sink.add(&entry(Some("Images/target.png"))),
        Ok(AddOutcome::Added)
    );

    assert_eq!(
        fs::read_to_string(path).expect("read backlog"),
        "target :: цель 📷 [image](Images/target.png)\n"
    );
}

#[test]
fn writes_a_relative_escaped_image_link() {
    let directory = TestDirectory::new();
    let backlog = directory.join("Backlog/Backlog.md");
    let image = directory.join("Images/my image#1.png");
    let sink = MarkdownSink::new(&backlog);
    let entry = entry(Some(&image.to_string_lossy()));

    assert_eq!(sink.add(&entry), Ok(AddOutcome::Added));

    assert_eq!(
        fs::read_to_string(backlog).expect("read backlog"),
        "target :: цель 📷 [image](../Images/my%20image%231.png)\n"
    );
}

#[test]
fn omits_the_image_indicator_and_separates_an_unterminated_line() {
    let directory = TestDirectory::new();
    let path = directory.join("Backlog.md");
    fs::write(&path, "existing :: entry").expect("seed backlog");
    let sink = MarkdownSink::new(&path);

    assert_eq!(sink.add(&entry(None)), Ok(AddOutcome::Added));

    assert_eq!(
        fs::read_to_string(path).expect("read backlog"),
        "existing :: entry\ntarget :: цель\n"
    );
}

#[test]
fn deduplicates_case_insensitive_lemma_prefixes_before_writing() {
    let directory = TestDirectory::new();
    let path = directory.join("Backlog.md");
    fs::write(&path, "Targeted :: уже сохранено\n").expect("seed backlog");
    let sink = MarkdownSink::new(&path);

    assert_eq!(sink.contains("target"), Ok(true));
    assert_eq!(
        sink.add(&entry(Some("Images/target.png"))),
        Ok(AddOutcome::Duplicate)
    );
    assert_eq!(
        fs::read_to_string(path).expect("read backlog"),
        "Targeted :: уже сохранено\n"
    );
}

#[test]
fn reports_missing_and_unrelated_entries() {
    let directory = TestDirectory::new();
    let path = directory.join("Backlog.md");
    let sink = MarkdownSink::new(&path);

    assert_eq!(sink.contains("target"), Ok(false));
    fs::write(&path, "other :: запись\n").expect("seed backlog");
    assert_eq!(sink.contains("target"), Ok(false));
}

#[test]
fn rejects_an_empty_lemma() {
    let directory = TestDirectory::new();
    let sink = MarkdownSink::new(directory.join("Backlog.md"));
    let mut entry = entry(None);
    entry.lemma = " \n ".to_owned();

    assert_eq!(
        sink.add(&entry),
        Err(SinkError::InvalidEntry(
            "lemma must not be empty".to_owned()
        ))
    );
}

#[test]
fn keeps_each_entry_on_one_line() {
    let directory = TestDirectory::new();
    let path = directory.join("Backlog.md");
    let sink = MarkdownSink::new(&path);
    let mut entry = entry(None);
    entry.lemma = "  multi\nword  ".to_owned();
    entry.translation = "первая строка\nвторая   строка".to_owned();

    assert_eq!(sink.add(&entry), Ok(AddOutcome::Added));

    assert_eq!(
        fs::read_to_string(path).expect("read backlog"),
        "multi word :: первая строка вторая строка\n"
    );
}
