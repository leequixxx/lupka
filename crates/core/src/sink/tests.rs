use std::fs;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicU64, Ordering};

use super::*;

static NEXT_TEST_DIRECTORY: AtomicU64 = AtomicU64::new(0);

struct TestDirectory(PathBuf);

impl TestDirectory {
    fn new() -> Self {
        let sequence = NEXT_TEST_DIRECTORY.fetch_add(1, Ordering::Relaxed);
        let path =
            std::env::temp_dir().join(format!("lupka-sink-test-{}-{sequence}", std::process::id()));
        fs::create_dir_all(&path).expect("create test directory");
        Self(path)
    }

    fn join(&self, path: &str) -> PathBuf {
        self.0.join(path)
    }
}

impl Drop for TestDirectory {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

#[test]
fn markdown_sink_appends_the_expected_entry_and_creates_parent_directories() {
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
fn markdown_sink_writes_a_relative_escaped_image_link() {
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
fn markdown_sink_omits_the_image_indicator_and_separates_an_unterminated_line() {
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
fn markdown_sink_deduplicates_case_insensitive_lemma_prefixes_before_writing() {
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
fn markdown_sink_reports_missing_and_unrelated_entries() {
    let directory = TestDirectory::new();
    let path = directory.join("Backlog.md");
    let sink = MarkdownSink::new(&path);

    assert_eq!(sink.contains("target"), Ok(false));
    fs::write(&path, "other :: запись\n").expect("seed backlog");
    assert_eq!(sink.contains("target"), Ok(false));
}

#[test]
fn markdown_sink_rejects_an_empty_lemma() {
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
fn markdown_sink_keeps_each_entry_on_one_line() {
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

#[test]
fn csv_sink_preserves_all_fields_with_standard_escaping() {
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
fn csv_sink_deduplicates_quoted_multiline_records_before_writing() {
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
fn csv_sink_rejects_malformed_input() {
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

#[test]
fn json_sink_preserves_complete_entries_in_a_camel_case_array() {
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
fn json_sink_deduplicates_without_rewriting_the_array() {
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
fn json_sink_rejects_data_that_is_not_an_entry_array() {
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

#[test]
fn jsonl_sink_appends_one_complete_camel_case_object_per_line() {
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
fn jsonl_sink_deduplicates_without_appending() {
    let directory = TestDirectory::new();
    let path = directory.join("Backlog.jsonl");
    let sink = JsonlSink::new(&path);
    assert_eq!(sink.add(&rich_entry()), Ok(AddOutcome::Added));
    let original = fs::read_to_string(&path).expect("read JSONL");

    assert_eq!(sink.contains("target"), Ok(true));
    assert_eq!(sink.add(&rich_entry()), Ok(AddOutcome::Duplicate));
    assert_eq!(fs::read_to_string(path).expect("read JSONL"), original);
}

#[test]
fn image_paths_use_stable_hashes_to_disambiguate_sanitization_collisions() {
    let first = image_path_for_lemma("Images".to_owned(), "foo/bar".to_owned())
        .expect("create first image path");
    let second = image_path_for_lemma("Images".to_owned(), "foo bar".to_owned())
        .expect("create second image path");

    assert_ne!(first, second);
    assert!(first.starts_with("Images/foo-bar-"));
    assert!(second.starts_with("Images/foo-bar-"));
    assert_eq!(
        first,
        image_path_for_lemma("Images".to_owned(), "foo/bar".to_owned())
            .expect("recreate first image path")
    );
}

#[test]
fn image_paths_use_sanitized_lemmas_without_escaping_the_images_directory() {
    let path = image_path_for_lemma(
        "/tmp/Lupka Images".to_owned(),
        "../../Coffee / tea".to_owned(),
    )
    .expect("create image path");

    let digest = Sha256::digest("../../coffee / tea".as_bytes());
    let filename = format!("coffee-tea-{digest:x}.png");
    assert_eq!(path, format!("/tmp/Lupka Images/{filename}"));
    assert_eq!(
        Path::new(&path).file_name().and_then(|name| name.to_str()),
        Some(filename.as_str())
    );
}

#[test]
fn image_paths_support_unicode_and_provide_a_nonempty_fallback() {
    let unicode_digest = Sha256::digest("кошка".as_bytes());
    assert_eq!(
        image_path_for_lemma("Images".to_owned(), "Кошка".to_owned()).expect("Unicode path"),
        format!("Images/кошка-{unicode_digest:x}.png")
    );
    let fallback_digest = Sha256::digest("📷".as_bytes());
    assert_eq!(
        image_path_for_lemma("Images".to_owned(), "📷".to_owned()).expect("fallback path"),
        format!("Images/entry-{fallback_digest:x}.png")
    );
}

fn rich_entry() -> LookupEntry {
    LookupEntry {
        lemma: "Targeted, \"quoted\"".to_owned(),
        translation: "цель, \"точная\"\nвторая строка".to_owned(),
        part_of_speech: "noun, verb".to_owned(),
        note: "A \"quoted\" note".to_owned(),
        context: "left, target\nright".to_owned(),
        source_app: "Test \"Game\"".to_owned(),
        image_path: Some("Images/target.png".to_owned()),
        timestamp: "2026-12-02T12:00:00Z".to_owned(),
    }
}

fn entry(image_path: Option<&str>) -> LookupEntry {
    LookupEntry {
        lemma: "target".to_owned(),
        translation: "цель".to_owned(),
        part_of_speech: "noun".to_owned(),
        note: "A result or objective.".to_owned(),
        context: "left target right".to_owned(),
        source_app: "Test Game".to_owned(),
        image_path: image_path.map(str::to_owned),
        timestamp: "2026-12-02T12:00:00Z".to_owned(),
    }
}
