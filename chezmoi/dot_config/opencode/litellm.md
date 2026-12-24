# OpenCode LiteLLM 모델

OpenCode에서 음성이나 이미지 요청을 받으면 `http://axiom.bun-bull.ts.net:4000/v1`의 LiteLLM API를 호출한다. 받아쓰기는 multipart/form-data로 model과 file을 전송한다. 음성 합성과 이미지 생성은 application/json을 사용한다. 음성 합성의 본문에는 model, input, voice, response_format을 넣고, 이미지 생성에는 model과 prompt를 넣는다. 이미지 요청에는 response_format이나 style을 넣지 않는다.

- 받아쓰기는 `POST /audio/transcriptions`에 `qwen3-asr-1.7b`를 사용하고 응답의 `text`를 보여준다.
- 음성 합성은 `POST /audio/speech`에 `qwen3-tts-1.7b`를 사용한다. 별도 요청이 없으면 `sohee` 음성의 WAV 파일로 저장한다.
- 이미지 생성은 `POST /images/generations`에 기본 모델 `moss-image-nsfw`를 사용한다. 사용자가 FLUX를 지정하면 `flux2-klein-4b`를 사용한다. 응답의 `data[0].b64_json`을 새 PNG 파일로 저장하고 경로를 알려준다.
