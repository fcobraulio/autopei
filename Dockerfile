FROM python:3.12-slim
COPY --from=ghcr.io/astral-sh/uv:latest /uv /uvx /bin/
WORKDIR /app
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1 UV_COMPILE_BYTECODE=1 UV_LINK_MODE=copy \
    PATH="/app/.venv/bin:$PATH"
# 1) dependências (camada em cache enquanto pyproject.toml/uv.lock não mudarem).
#    --no-cache: não deixa a cópia dos pacotes baixados dentro da imagem (~0,4 GB a menos).
COPY pyproject.toml uv.lock .python-version ./
RUN uv sync --frozen --no-dev --no-install-project --no-cache
# 2) código
COPY . .
# roda sem privilégios de root (só lê /app; sem chown, que duplicaria a camada das dependências)
RUN useradd --create-home --uid 1000 autopei
USER autopei
EXPOSE 8501
HEALTHCHECK --interval=30s --timeout=5s --retries=3 \
    CMD python -c "import urllib.request;urllib.request.urlopen('http://localhost:8501/_stcore/health')"
CMD ["streamlit", "run", "app.py", "--server.port=8501", "--server.address=0.0.0.0", "--server.headless=true"]
