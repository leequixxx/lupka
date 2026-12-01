use super::*;

#[test]
fn parses_the_complete_response_contract() {
    let translation = parse_translation_response(
        "mieczem",
        r#"{
            "lemma": "miecz",
            "translation": "меч",
            "part_of_speech": "noun, masculine",
            "note": "instrumental singular"
        }"#,
    )
    .unwrap();

    assert_eq!(
        translation,
        Translation {
            lemma: "miecz".to_owned(),
            translation: "меч".to_owned(),
            part_of_speech: "noun, masculine".to_owned(),
            note: "instrumental singular".to_owned(),
        }
    );
}

#[test]
fn extracts_json_from_a_markdown_fence_and_surrounding_text() {
    let response =
        "Here is the result:\n```json\n{\"lemma\":\"pójść\",\"translation\":\"пойти\"}\n```\nDone.";

    let translation = parse_translation_response("poszedłem", response).unwrap();

    assert_eq!(translation.lemma, "pójść");
    assert_eq!(translation.translation, "пойти");
    assert_eq!(translation.part_of_speech, "");
    assert_eq!(translation.note, "");
}

#[test]
fn skips_invalid_braces_before_the_translation_object() {
    let response = "{not JSON}\n{\"translation\":\"меч\",\"note\":\"a {nested} brace pair\"}";

    let translation = parse_translation_response("mieczem", response).unwrap();

    assert_eq!(translation.lemma, "mieczem");
    assert_eq!(translation.translation, "меч");
    assert_eq!(translation.note, "a {nested} brace pair");
}

#[test]
fn missing_and_null_fields_degrade_to_defaults() {
    let translation = parse_translation_response(
        "mieczem",
        r#"{"lemma":null,"translation":null,"part_of_speech":null}"#,
    )
    .unwrap();

    assert_eq!(translation.lemma, "mieczem");
    assert_eq!(translation.translation, "");
    assert_eq!(translation.part_of_speech, "");
    assert_eq!(translation.note, "");
}

#[test]
fn empty_lemma_falls_back_to_the_original_word() {
    let translation =
        parse_translation_response("mieczem", r#"{"lemma":"  ","translation":"меч"}"#).unwrap();

    assert_eq!(translation.lemma, "mieczem");
}

#[test]
fn malformed_output_returns_an_error_without_echoing_it() {
    let error = parse_translation_response("mieczem", "private response without JSON").unwrap_err();

    assert_eq!(
        error,
        TranslationError::InvalidResponse("no valid translation JSON object was found".to_owned())
    );
    assert!(!error.to_string().contains("private response"));
}
