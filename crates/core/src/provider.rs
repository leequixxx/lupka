use std::time::Duration;

use reqwest::{Url, blocking::Client};
use serde::{Deserialize, Serialize};

use crate::{Translation, TranslationError, translation::parse_translation_response};

const REQUEST_TIMEOUT: Duration = Duration::from_secs(30);

#[derive(uniffi::Record)]
pub struct OpenAIProviderConfig {
    pub base_url: String,
    pub api_key: String,
    pub model: String,
}

#[derive(Debug, Clone, Eq, PartialEq, uniffi::Record)]
pub struct TranslationRequest {
    pub word: String,
    pub context: String,
    pub source: String,
    pub target: String,
}

#[derive(Serialize)]
struct ChatCompletionRequest<'a> {
    model: &'a str,
    messages: [ChatMessage<'a>; 2],
}

#[derive(Serialize)]
struct ChatMessage<'a> {
    role: &'a str,
    content: String,
}

#[derive(Serialize)]
struct PromptInput<'a> {
    word: &'a str,
    context: &'a str,
    source: &'a str,
    target: &'a str,
}

#[derive(Deserialize)]
struct ChatCompletionResponse {
    choices: Vec<ChatChoice>,
}

#[derive(Deserialize)]
struct ChatChoice {
    message: ChatResponseMessage,
}

#[derive(Deserialize)]
struct ChatResponseMessage {
    content: Option<String>,
}

#[uniffi::export]
pub fn translate_with_openai(
    config: OpenAIProviderConfig,
    request: TranslationRequest,
) -> Result<Translation, TranslationError> {
    validate_request(&request)?;
    let url = chat_completions_url(&config.base_url)?;
    if config.api_key.trim().is_empty() {
        return Err(TranslationError::InvalidConfiguration(
            "apiKey must not be empty".to_owned(),
        ));
    }
    if config.model.trim().is_empty() {
        return Err(TranslationError::InvalidConfiguration(
            "model must not be empty".to_owned(),
        ));
    }

    let client = Client::builder()
        .timeout(REQUEST_TIMEOUT)
        .build()
        .map_err(|_| {
            TranslationError::RequestFailed("could not initialize the HTTP client".to_owned())
        })?;
    let body = ChatCompletionRequest {
        model: &config.model,
        messages: [
            ChatMessage {
                role: "system",
                content: system_prompt(&request),
            },
            ChatMessage {
                role: "user",
                content: serde_json::to_string(&PromptInput {
                    word: &request.word,
                    context: &request.context,
                    source: &request.source,
                    target: &request.target,
                })
                .map_err(|_| {
                    TranslationError::RequestFailed("could not encode the prompt".to_owned())
                })?,
            },
        ],
    };

    let response = client
        .post(url)
        .bearer_auth(&config.api_key)
        .json(&body)
        .send()
        .map_err(|error| {
            let message = if error.is_timeout() {
                "the request timed out"
            } else if error.is_connect() {
                "could not connect to the provider"
            } else {
                "the request could not be sent"
            };
            TranslationError::RequestFailed(message.to_owned())
        })?;

    if !response.status().is_success() {
        return Err(TranslationError::HttpStatus(response.status().as_u16()));
    }

    let completion: ChatCompletionResponse = response.json().map_err(|_| {
        TranslationError::InvalidResponse("the completion envelope is not valid JSON".to_owned())
    })?;
    let content = completion
        .choices
        .into_iter()
        .next()
        .and_then(|choice| choice.message.content)
        .ok_or_else(|| {
            TranslationError::InvalidResponse("the first choice has no message content".to_owned())
        })?;

    parse_translation_response(&request.word, &content)
}

fn validate_request(request: &TranslationRequest) -> Result<(), TranslationError> {
    for (name, value) in [
        ("word", &request.word),
        ("source", &request.source),
        ("target", &request.target),
    ] {
        if value.trim().is_empty() {
            return Err(TranslationError::InvalidConfiguration(format!(
                "{name} must not be empty"
            )));
        }
    }
    Ok(())
}

fn chat_completions_url(base_url: &str) -> Result<Url, TranslationError> {
    let mut url = Url::parse(base_url.trim()).map_err(|_| {
        TranslationError::InvalidConfiguration("baseURL must be a valid URL".to_owned())
    })?;
    if !matches!(url.scheme(), "http" | "https") || url.host_str().is_none() {
        return Err(TranslationError::InvalidConfiguration(
            "baseURL must use HTTP or HTTPS and include a host".to_owned(),
        ));
    }
    if !url.username().is_empty()
        || url.password().is_some()
        || url.query().is_some()
        || url.fragment().is_some()
    {
        return Err(TranslationError::InvalidConfiguration(
            "baseURL must not contain credentials, a query, or a fragment".to_owned(),
        ));
    }

    let path = format!("{}/chat/completions", url.path().trim_end_matches('/'));
    url.set_path(&path);
    Ok(url)
}

fn system_prompt(request: &TranslationRequest) -> String {
    format!(
        "You translate words for language learners. Translate the supplied word as used in its context from {source} to {target}. Return only one JSON object with this schema: {{\"lemma\":\"dictionary form (infinitive / nominative singular / masculine)\",\"translation\":\"contextual translation, 1-3 words\",\"part_of_speech\":\"noun, masculine / verb / adjective ...\",\"note\":\"word form in the text or a nuance; may be empty\"}}. Use the original word as lemma when no better dictionary form is known. Do not wrap the JSON in Markdown.",
        source = request.source,
        target = request.target,
    )
}

#[cfg(test)]
mod tests {
    use std::{
        io::{Read, Write},
        net::{TcpListener, TcpStream},
        sync::mpsc::{self, Receiver},
        thread::{self, JoinHandle},
    };

    use serde_json::Value;

    use super::*;

    struct MockResponse {
        status: &'static str,
        body: String,
    }

    struct MockServer {
        base_url: String,
        request: Receiver<String>,
        handle: JoinHandle<()>,
    }

    impl MockServer {
        fn start(response: MockResponse) -> Self {
            let listener = TcpListener::bind("127.0.0.1:0").unwrap();
            let address = listener.local_addr().unwrap();
            let (sender, request) = mpsc::channel();
            let handle = thread::spawn(move || {
                let (mut stream, _) = listener.accept().unwrap();
                stream
                    .set_read_timeout(Some(Duration::from_secs(5)))
                    .unwrap();
                let request = read_request(&mut stream);
                sender.send(request).unwrap();
                write!(
                    stream,
                    "HTTP/1.1 {}\r\nContent-Type: application/json\r\nContent-Length: {}\r\nConnection: close\r\n\r\n{}",
                    response.status,
                    response.body.len(),
                    response.body
                )
                .unwrap();
            });
            Self {
                base_url: format!("http://{address}/v1"),
                request,
                handle,
            }
        }

        fn finish(self) -> String {
            let request = self.request.recv_timeout(Duration::from_secs(5)).unwrap();
            self.handle.join().unwrap();
            request
        }
    }

    fn read_request(stream: &mut TcpStream) -> String {
        let mut bytes = Vec::new();
        let mut chunk = [0; 4096];
        let header_end = loop {
            let count = stream.read(&mut chunk).unwrap();
            assert_ne!(count, 0, "connection closed before the headers arrived");
            bytes.extend_from_slice(&chunk[..count]);
            if let Some(position) = bytes.windows(4).position(|window| window == b"\r\n\r\n") {
                break position + 4;
            }
        };
        let headers = String::from_utf8(bytes[..header_end].to_vec()).unwrap();
        let content_length = headers
            .lines()
            .find_map(|line| {
                let (name, value) = line.split_once(':')?;
                name.eq_ignore_ascii_case("content-length")
                    .then(|| value.trim().parse::<usize>().unwrap())
            })
            .unwrap();
        while bytes.len() < header_end + content_length {
            let count = stream.read(&mut chunk).unwrap();
            assert_ne!(count, 0, "connection closed before the body arrived");
            bytes.extend_from_slice(&chunk[..count]);
        }
        String::from_utf8(bytes).unwrap()
    }

    fn config(server: &MockServer) -> OpenAIProviderConfig {
        OpenAIProviderConfig {
            base_url: server.base_url.clone(),
            api_key: "test-secret".to_owned(),
            model: "test-model".to_owned(),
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
            api_key: "test-secret".to_owned(),
            model: "test-model".to_owned(),
        };
        assert!(matches!(
            translate_with_openai(invalid_config, request()),
            Err(TranslationError::InvalidConfiguration(_))
        ));

        invalid_config = OpenAIProviderConfig {
            base_url: "https://example.com/v1".to_owned(),
            api_key: " ".to_owned(),
            model: "test-model".to_owned(),
        };
        assert!(matches!(
            translate_with_openai(invalid_config, request()),
            Err(TranslationError::InvalidConfiguration(_))
        ));

        invalid_config = OpenAIProviderConfig {
            base_url: "https://example.com/v1".to_owned(),
            api_key: "test-secret".to_owned(),
            model: " ".to_owned(),
        };
        assert!(matches!(
            translate_with_openai(invalid_config, request()),
            Err(TranslationError::InvalidConfiguration(_))
        ));
    }
}
