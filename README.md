# ⚖️ Lexora - AI Legal Assistant

Lexora is an AI-powered legal assistant developed using Flutter that helps users obtain quick, contextual, and reliable legal information through natural language conversations. Unlike conventional AI chatbots that immediately generate responses, Lexora incorporates an intelligent ambiguity resolution layer that detects missing legal context, asks clarifying questions, and then generates more precise legal responses.

The project was developed as a research-oriented legal AI application focusing on reducing ambiguity in legal question answering while providing a modern, responsive, and user-friendly mobile experience.

---

# ✨ Features

- 🤖 AI-powered legal question answering
- ⚖️ Intelligent legal ambiguity detection
- 💬 Interactive clarification dialogue before generating responses
- 🧠 Context-aware conversation handling
- 📷 Image-based legal document analysis
- 📑 Markdown response rendering
- ⏹️ Streaming response generation with stop functionality
- 📜 Conversation history management
- ⚡ Fast and responsive Flutter UI
- 🌙 Modern dark-themed interface
- 📱 Cross-platform Flutter application

---

# Problem Statement

Legal queries are often ambiguous due to missing information such as jurisdiction, legal domain, user role, or case-specific context. Traditional AI assistants typically make assumptions without informing users, which can result in misleading or legally inaccurate responses.

Lexora addresses this challenge by introducing an ambiguity detection and clarification layer that explicitly identifies missing legal assumptions before generating responses, thereby improving response reliability and transparency.

---

# System Architecture

```
                 User
                   │
                   ▼
          Flutter Mobile Application
                   │
                   ▼
          Query Processing Module
                   │
                   ▼
      Ambiguity Detection Engine
                   │
      ┌────────────┴────────────┐
      │                         │
Ambiguity Found?            No Ambiguity
      │                         │
      ▼                         ▼
Clarification Dialog      AI Processing
      │                         │
      └────────────┬────────────┘
                   ▼
            Gemini AI API
                   │
                   ▼
        Legal Response Generation
                   │
                   ▼
             Response Rendering
```

---

# Tech Stack

## Frontend

- Flutter
- Dart

## State Management

- Provider

## AI Model

- Google Gemini API

## Packages

- provider
- http
- flutter_dotenv
- image_picker
- flutter_markdown
- animated_text_kit
- flutter_spinkit
- loading_indicator
- async

---

# Project Structure

```
lib/
│
├── chat_screen.dart
├── providers.dart
├── main.dart
├── widgets/
├── services/
└── ...

assets/
└── images/

android/
ios/
```

---

# Core Modules

## 1. User Interface

Provides an intuitive Flutter-based chat interface with smooth animations, markdown rendering, and conversation management.

---

## 2. Query Processing

Processes user input before sending it to the AI model.

Responsibilities include:

- Input validation
- Conversation handling
- Context management

---

## 3. Ambiguity Detection Layer

One of Lexora's primary contributions.

This layer identifies missing legal assumptions including:

- Jurisdiction
- Applicable law
- User role
- Legal domain
- Missing factual information

Instead of immediately generating an answer, Lexora asks clarification questions whenever necessary.

---

## 4. AI Response Engine

Communicates with Google's Gemini API to generate legal responses after ambiguity resolution.

---

## 5. Image Analysis Module

Allows users to upload legal documents or images for AI-assisted analysis.

---

## 6. Conversation Management

Maintains conversation flow and context for improved response quality.

---

# Application Workflow

1. User submits a legal query.
2. Lexora analyzes the query.
3. Ambiguity detection identifies missing assumptions.
4. Clarification questions are generated (if required).
5. User provides additional information.
6. Gemini generates a contextual legal response.
7. Response is rendered with markdown formatting.
8. Conversation continues with maintained context.

---

# Installation

## Clone Repository

```bash
git clone https://github.com/ksvignesh196/Lexora.git
```

Navigate into the project.

```bash
cd Lexora
```

---

## Install Dependencies

```bash
flutter pub get
```

---

## Configure Environment Variables

Create a `.env` file in the project root.

Example:

```env
GEMINI_API_KEY=YOUR_API_KEY
```

---

## Run Application

```bash
flutter run
```

---

# Environment Variables

| Variable | Description |
|----------|-------------|
| GEMINI_API_KEY | Google Gemini API Key |

---

# Screenshots

Add screenshots here.

```
assets/screenshots/

Home Screen
Chat Interface
Image Analysis
Clarification Dialog
```

---

# Research Contribution

Lexora introduces a clarification-first interaction model for legal AI assistants.

Rather than generating potentially incorrect answers from incomplete user input, the application explicitly identifies ambiguity and requests additional legal context before invoking the language model.

This design improves transparency and aims to reduce inaccurate legal guidance caused by implicit assumptions.

---

# Future Enhancements

- Voice interaction
- OCR for legal documents
- Multi-language legal assistance
- Citation-based legal references
- Local legal database integration
- Case law retrieval
- Conversation export
- User authentication
- Cloud synchronization
- Offline knowledge base

---

# Disclaimer

Lexora is intended for educational and research purposes only.

The application does not provide professional legal advice and should not be considered a substitute for consultation with a qualified legal practitioner.

---

# License

This project is released under the MIT License.

---

# Author

**Vignesh K S**

B.Tech Computer Science and Engineering (Cyber Security)

VIT Chennai

GitHub: https://github.com/ksvignesh196

---

# Acknowledgements

- Flutter
- Google Gemini API
- Provider Package
- Flutter Community
- Open-source contributors
