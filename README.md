# Employee Assistant

An AI-powered employee management assistant built using Ruby, Ollama, MCP and React.

This is a personal learning project focused on understanding how LLM-powered applications and AI agents work under the hood.

The idea is to build an AI assistant that can understand natural language questions, decide which tools to use, retrieve information from an external application and generate responses based on actual data.

Rather than relying on a hosted LLM API, I'm experimenting with locally running models using Ollama.

## What I'm Building

The Employee Assistant allows users to interact with employee management data through a conversational interface.

For example:

- How many employees are in Engineering?
- Who is the CTO in Engineering?
- Find employees working in Finance.
- Generate an employee report for Sales.
- Show me the complete profile of an employee.

The assistant uses an LLM to interpret questions and dynamically invoke MCP tools, resources and prompts exposed by a separate Rails application.

## Architecture

The project is split into separate components:

```text
              React + TypeScript
                 Chat Interface
                      |
                      v
                 Sinatra API
                      |
                      v
             Ruby AI Agent
                      |
          +-----------+-----------+
          |                       |
          v                       v
       Ollama                 MCP Client
    (Local LLM)                    |
                                  |
                                  v
                         Employee MCP Server
                            (Rails App)
                                  |
                                  v
                              PostgreSQL

              PostgreSQL
          (Conversation History)
```

## Key Features

### AI Agent

- Uses Ollama with the Qwen 2.5 3B model.
- Processes natural language questions.
- Dynamically discovers available MCP tools.
- Converts MCP tool definitions into Ollama-compatible function schemas.
- Supports LLM-driven tool selection and execution.
- Executes multiple tool-calling rounds to complete requests.

### MCP Integration

- Connects to a separate Rails MCP server.
- Discovers MCP tools, resources, resource templates and prompts.
- Executes employee-related tools based on the model's decisions.
- Retrieves employee profiles through resource templates.
- Supports MCP prompts for department reports and overviews.

### Conversation Management

- Stores conversations and messages in PostgreSQL.
- Supports conversation history and follow-up questions.
- Restores previous conversation context.
- Uses a context builder to manage the messages sent to the LLM.

### Web Interface

- React and TypeScript-based chat interface.
- Conversation sidebar.
- Create and browse conversations.
- Load previous conversation messages.
- Sinatra-based Ruby API for backend communication.

## Tech Stack

| Component | Technology |
|---|---|
| Backend | Ruby |
| AI Agent | Ruby |
| LLM Runtime | Ollama |
| Language Model | Qwen 2.5 3B |
| AI Integration | Model Context Protocol |
| MCP Client | Ruby MCP SDK |
| API | Sinatra |
| Frontend | React, TypeScript |
| Database | PostgreSQL |
| Rails Integration | Employee MCP Server |

## What I'm Learning

This project is helping me explore several areas of applied AI engineering:

- How LLMs interact with external tools.
- Function calling and tool orchestration.
- Building AI agents without relying entirely on agent frameworks.
- Integrating local LLMs with backend applications.
- MCP client-server architecture.
- Conversation memory and context management.
- Token usage and context-window management.
- Designing APIs for AI-powered applications.
- Connecting an AI backend to a conversational web interface.

## Roadmap

This is an ongoing project. Some areas I'm working towards:

- Complete integration between the React chat interface and the AI agent.
- Stream AI responses to the frontend.
- Improve conversation context and memory management.
- Improve tool execution reliability and error handling.
- Add better observability for LLM requests and tool executions.
- Explore additional MCP capabilities and AI agent patterns.

## Project Philosophy

I'm building this project from the fundamentals to understand what happens behind an AI assistant.

Instead of simply using an existing agent framework, I want to understand the underlying concepts: how messages are constructed, how tools are selected, how external operations are executed, how results are fed back to the model and how conversation context is maintained.

This is primarily a learning and experimentation project, and I'll continue evolving it as I explore the world of LLMs and applied AI engineering.

