use serde_json::Value;

use super::{
    mock_server::{MockResponse, MockServer},
    *,
};

fn config(server: &MockServer) -> OpenAIProviderConfig {
    OpenAIProviderConfig {
        base_url: server.base_url.clone(),
        api_key: Some("test-secret".to_owned()),
        model: "test-model".to_owned(),
        reasoning_effort: Some("low".to_owned()),
    }
}

fn request() -> TranslationRequest {
    TranslationRequest {
        word: "mieczem".to_owned(),
        context: "Wojownik trzyma mieczem w dłoni.".to_owned(),
        source: "Polish".to_owned(),
        target: "Russian".to_owned(),
    }
}

fn completion(content: &str) -> String {
    serde_json::json!({
        "choices": [{"message": {"content": content}}]
    })
    .to_string()
}

#[test]
fn sends_the_prompt_contract_and_parses_the_mock_response() {
    let server = MockServer::start(MockResponse {
        status: "200 OK",
        body: completion(
            "```json\n{\"lemma\":\"miecz\",\"translation\":\"меч\",\"part_of_speech\":\"noun, masculine\",\"note\":\"instrumental singular\"}\n```",
        ),
    });

    let translation = translate_with_openai(config(&server), request()).unwrap();
    let request = server.finish();

    assert!(request.starts_with("POST /v1/chat/completions HTTP/1.1\r\n"));
    assert!(
        request
            .to_ascii_lowercase()
            .contains("authorization: bearer test-secret\r\n")
    );
    let body_start = request.find("\r\n\r\n").unwrap() + 4;
    let body: Value = serde_json::from_str(&request[body_start..]).unwrap();
    assert_eq!(body["model"], "test-model");
    assert_eq!(body["reasoning_effort"], "low");
    assert_eq!(body["messages"][0]["role"], "system");
    assert!(
        body["messages"][0]["content"]
            .as_str()
            .unwrap()
            .contains("part_of_speech")
    );
    assert_eq!(body["messages"][1]["role"], "user");
    let prompt: Value =
        serde_json::from_str(body["messages"][1]["content"].as_str().unwrap()).unwrap();
    assert_eq!(prompt["word"], "mieczem");
    assert_eq!(prompt["context"], "Wojownik trzyma mieczem w dłoni.");
    assert_eq!(prompt["source"], "Polish");
    assert_eq!(prompt["target"], "Russian");
    assert_eq!(translation.lemma, "miecz");
    assert_eq!(translation.translation, "меч");
    assert_eq!(translation.part_of_speech, "noun, masculine");
    assert_eq!(translation.note, "instrumental singular");
}

#[test]
fn unauthenticated_requests_omit_authorization() {
    let server = MockServer::start(MockResponse {
        status: "200 OK",
        body: completion(r#"{"translation":"меч"}"#),
    });
    let mut config = config(&server);
    config.api_key = None;

    let translation = translate_with_openai(config, request()).unwrap();
    let recorded = server.finish();
    let (headers, _) = recorded.split_once("\r\n\r\n").unwrap();
    assert!(!headers.to_ascii_lowercase().contains("\r\nauthorization:"));
    assert_eq!(translation.translation, "меч");
}

#[test]
fn omits_reasoning_effort_when_it_is_not_configured() {
    let server = MockServer::start(MockResponse {
        status: "200 OK",
        body: completion("{}"),
    });
    let mut config = config(&server);
    config.reasoning_effort = None;

    translate_with_openai(config, request()).unwrap();
    let request = server.finish();

    let body_start = request.find("\r\n\r\n").unwrap() + 4;
    let body: Value = serde_json::from_str(&request[body_start..]).unwrap();
    assert!(body.get("reasoning_effort").is_none());
}

#[test]
fn provider_errors_do_not_include_the_key_or_response_body() {
    let server = MockServer::start(MockResponse {
        status: "401 Unauthorized",
        body: "{\"error\":\"private provider detail\"}".to_owned(),
    });

    let error = translate_with_openai(config(&server), request()).unwrap_err();
    server.finish();

    assert_eq!(error, TranslationError::HttpStatus(401));
    assert!(!error.to_string().contains("test-secret"));
    assert!(!error.to_string().contains("private provider detail"));
}

#[test]
fn malformed_model_output_returns_a_safe_error() {
    let server = MockServer::start(MockResponse {
        status: "200 OK",
        body: completion("private malformed model output"),
    });

    let error = translate_with_openai(config(&server), request()).unwrap_err();
    server.finish();

    assert!(matches!(error, TranslationError::InvalidResponse(_)));
    assert!(!error.to_string().contains("private malformed model output"));
}

#[test]
fn missing_message_content_returns_an_error() {
    let server = MockServer::start(MockResponse {
        status: "200 OK",
        body: "{\"choices\":[]}".to_owned(),
    });

    let error = translate_with_openai(config(&server), request()).unwrap_err();
    server.finish();

    assert_eq!(
        error,
        TranslationError::InvalidResponse("the first choice has no message content".to_owned())
    );
}

#[test]
fn rejects_invalid_configuration_before_connecting() {
    let mut invalid_config = OpenAIProviderConfig {
        base_url: "https://user:test-secret@example.com/v1".to_owned(),
        api_key: Some("test-secret".to_owned()),
        model: "test-model".to_owned(),
        reasoning_effort: Some("low".to_owned()),
    };
    assert!(matches!(
        translate_with_openai(invalid_config, request()),
        Err(TranslationError::InvalidConfiguration(_))
    ));

    invalid_config = OpenAIProviderConfig {
        base_url: "https://example.com/v1".to_owned(),
        api_key: Some(" ".to_owned()),
        model: "test-model".to_owned(),
        reasoning_effort: Some("low".to_owned()),
    };
    assert!(matches!(
        translate_with_openai(invalid_config, request()),
        Err(TranslationError::InvalidConfiguration(_))
    ));

    invalid_config = OpenAIProviderConfig {
        base_url: "https://example.com/v1".to_owned(),
        api_key: Some("test-secret".to_owned()),
        model: " ".to_owned(),
        reasoning_effort: None,
    };
    assert!(matches!(
        translate_with_openai(invalid_config, request()),
        Err(TranslationError::InvalidConfiguration(_))
    ));

    invalid_config = OpenAIProviderConfig {
        base_url: "https://example.com/v1".to_owned(),
        api_key: Some("test-secret".to_owned()),
        model: "test-model".to_owned(),
        reasoning_effort: Some(" ".to_owned()),
    };
    assert!(matches!(
        translate_with_openai(invalid_config, request()),
        Err(TranslationError::InvalidConfiguration(_))
    ));
}
