  import { useEffect, useState } from "react";
  import {
    getConversations,
    createConversation,
    getMessages,
    type Conversation,
  } from "./api";
  import {
    Bot,
    Plus,
    MessageSquare,
    Send,
    PanelLeftClose,
    PanelLeft,
    User,
  } from "lucide-react";
  import "./App.css";

  type Message = {
    id: number;
    role: "user" | "assistant";
    content: string;
  };

  function App() {
    const [messages, setMessages] = useState<Message[]>([]);
    const [input, setInput] = useState("");
    const [sidebarOpen, setSidebarOpen] = useState(true);

    const [conversations, setConversations] = useState<Conversation[]>([]);
    const [activeConversationId, setActiveConversationId] = useState<string | null>(null);
    const [loadingConversations, setLoadingConversations] = useState(true);

    useEffect(() => {
      async function loadConversations() {
        try {
          const data = await getConversations();
          setConversations(data);
        } catch (error) {
          console.error("Failed to load conversations:", error);
        } finally {
          setLoadingConversations(false);
        }
      }

      loadConversations();
    }, []);

    const selectConversation = async (conversationId: string) => {
      try {
        setActiveConversationId(conversationId);

        const data = await getMessages(conversationId);

        setMessages(
          data
            .filter((message) => message.role === "user" || message.role === "assistant")
            .map((message) => ({
              id: Number(message.id),
              role: message.role as "user" | "assistant",
              content: message.content || "",
            }))
        );
      } catch (error) {
        console.error("Failed to load messages:", error);
      }
    };

    const sendMessage = () => {
      const content = input.trim();

      if (!content) return;

      setMessages((previous) => [
        ...previous,
        {
          id: Date.now(),
          role: "user",
          content,
        },
      ]);

      setInput("");
    };

    const startNewChat = async () => {
      try {
        const conversation = await createConversation();

        setConversations((previous) => [
          conversation,
          ...previous,
        ]);

        setActiveConversationId(conversation.id);
        setMessages([]);
      } catch (error) {
        console.error("Failed to create conversation:", error);
      }
    };

    return (
      <div className="app-container">
        <aside className={`sidebar ${sidebarOpen ? "" : "collapsed"}`}>
          <div className="sidebar-header">
            <div className="brand">
              <Bot size={25} />
              {sidebarOpen && <span>Employee Assistant</span>}
            </div>

            <button
              className="icon-button"
              onClick={() => setSidebarOpen(false)}
              title="Close sidebar"
            >
              <PanelLeftClose size={19} />
            </button>
          </div>

          <button className="new-chat-button" onClick={startNewChat}>
            <Plus size={18} />
            {sidebarOpen && <span>New chat</span>}
          </button>

          {sidebarOpen && (
            <div className="history-section">
              <p className="section-label">Your conversations</p>

              {loadingConversations ? (
                <p className="empty-history">Loading...</p>
              ) : conversations.length === 0 ? (
                <p className="empty-history">No conversations yet</p>
              ) : (
                conversations.map((conversation) => (
                  <button
                    key={conversation.id}
                    className={`conversation-item ${
                      activeConversationId === conversation.id ? "active" : ""
                    }`}
                    onClick={() => selectConversation(conversation.id)}
                    title={conversation.title}
                  >
                    <MessageSquare size={16} />
                    <span>{conversation.title}</span>
                  </button>
                ))
              )}
            </div>
          )}

          {!sidebarOpen && (
            <button
              className="icon-button expand-button"
              onClick={() => setSidebarOpen(true)}
              title="Open sidebar"
            >
              <PanelLeft size={19} />
            </button>
          )}

          <div className="sidebar-footer">
            {sidebarOpen && <span>Powered by Ollama</span>}
          </div>
        </aside>

        <main className="chat-main">
          <header className="chat-header">
            {!sidebarOpen && (
              <button
                className="icon-button"
                onClick={() => setSidebarOpen(true)}
              >
                <PanelLeft size={19} />
              </button>
            )}

            <span>Employee Assistant</span>
          </header>

          <section className="chat-content">
            {messages.length === 0 ? (
              <div className="welcome-screen">
                <div className="welcome-icon">
                  <Bot size={34} />
                </div>

                <h1>How can I help you today?</h1>

                <p>
                  Ask me anything about your employees and departments.
                </p>

                <div className="suggestion-list">
                  <button
                    onClick={() =>
                      setInput("How many employees are in Engineering?")
                    }
                  >
                    How many employees are in Engineering?
                  </button>

                  <button
                    onClick={() =>
                      setInput("Who is the CFO in Finance?")
                    }
                  >
                    Who is the CFO in Finance?
                  </button>

                  <button
                    onClick={() =>
                      setInput("Generate an employee report for Sales.")
                    }
                  >
                    Generate an employee report for Sales.
                  </button>
                </div>
              </div>
            ) : (
              <div className="messages-container">
                {messages.map((message) => (
                  <div
                    key={message.id}
                    className={`message ${message.role}`}
                  >
                    <div className="message-avatar">
                      {message.role === "user" ? (
                        <User size={18} />
                      ) : (
                        <Bot size={18} />
                      )}
                    </div>

                    <div className="message-content">
                      {message.content}
                    </div>
                  </div>
                ))}
              </div>
            )}
          </section>

          <footer className="chat-footer">
            <div className="input-container">
              <textarea
                value={input}
                onChange={(event) => setInput(event.target.value)}
                onKeyDown={(event) => {
                  if (event.key === "Enter" && !event.shiftKey) {
                    event.preventDefault();
                    sendMessage();
                  }
                }}
                placeholder="Ask about employees..."
                rows={1}
              />

              <button
                className="send-button"
                onClick={sendMessage}
                disabled={!input.trim()}
                title="Send message"
              >
                <Send size={18} />
              </button>
            </div>

            <p className="footer-note">
              Employee Assistant can make mistakes. Verify important information.
            </p>
          </footer>
        </main>
      </div>
    );
  }

  export default App;
