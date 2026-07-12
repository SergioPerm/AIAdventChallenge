const state = { messages: [], apiKey: sessionStorage.getItem("aiadvent-day30-key") || "" };
const status = document.querySelector("#status");
const keyInput = document.querySelector("#api-key");
const connectButton = document.querySelector("#connect");
const modelSelect = document.querySelector("#model");
const messageInput = document.querySelector("#message");
const sendButton = document.querySelector("#send");
const messagesElement = document.querySelector("#messages");

function setStatus(text, kind = "") {
  status.textContent = text;
  status.className = `status ${kind}`;
}

function authHeaders() {
  return { "Content-Type": "application/json", "X-API-Key": state.apiKey };
}

function renderMessages() {
  messagesElement.replaceChildren();
  for (const message of state.messages) {
    const item = document.createElement("article");
    item.className = `message ${message.role}`;
    const role = document.createElement("small");
    role.textContent = message.role === "user" ? "Вы" : "Локальная модель";
    const body = document.createElement("p");
    body.textContent = message.content;
    item.append(role, body);
    messagesElement.append(item);
  }
  messagesElement.scrollTop = messagesElement.scrollHeight;
}

async function connect() {
  state.apiKey = keyInput.value.trim();
  if (!state.apiKey) return setStatus("Введите ключ", "error");
  setStatus("Проверяю доступ…");
  try {
    const response = await fetch("/v1/models", { headers: authHeaders() });
    if (!response.ok) throw new Error(response.status === 401 ? "Неверный ключ" : "Модель недоступна");
    const { data } = await response.json();
    if (!data.length) throw new Error("Ни одна разрешённая модель не загружена в Ollama");
    modelSelect.replaceChildren(...data.map(({ id }) => new Option(id, id)));
    modelSelect.disabled = false;
    messageInput.disabled = false;
    sendButton.disabled = false;
    sessionStorage.setItem("aiadvent-day30-key", state.apiKey);
    setStatus("Подключено", "ready");
  } catch (error) {
    setStatus(error.message || "Ошибка подключения", "error");
  }
}

async function sendMessage(event) {
  event.preventDefault();
  const content = messageInput.value.trim();
  if (!content) return;
  state.messages.push({ role: "user", content });
  messageInput.value = "";
  renderMessages();
  sendButton.disabled = true;
  setStatus("Генерация ответа…");
  try {
    const response = await fetch("/v1/chat/completions", {
      method: "POST",
      headers: authHeaders(),
      body: JSON.stringify({ model: modelSelect.value, messages: state.messages, max_tokens: 384, temperature: 0.1 }),
    });
    const body = await response.json();
    if (!response.ok) throw new Error(body.detail || body.error?.message || "Ошибка модели");
    state.messages.push({ role: "assistant", content: body.choices?.[0]?.message?.content || "Пустой ответ" });
    renderMessages();
    setStatus("Подключено", "ready");
  } catch (error) {
    setStatus(error.message || "Ошибка запроса", "error");
  } finally {
    sendButton.disabled = false;
    messageInput.focus();
  }
}

connectButton.addEventListener("click", connect);
document.querySelector("#composer").addEventListener("submit", sendMessage);
document.querySelector("#clear").addEventListener("click", () => { state.messages = []; renderMessages(); });
keyInput.value = state.apiKey;
if (state.apiKey) connect(); else setStatus("Нужен ключ доступа");
