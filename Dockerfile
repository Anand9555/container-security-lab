FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app

# Update OS packages and vulnerable Python tooling
RUN apt-get update \
    && apt-get upgrade -y \
    && python -m pip install --no-cache-dir --upgrade pip \
    && python -m pip install --no-cache-dir --force-reinstall "setuptools==78.1.1" \
    && python -c "import setuptools; assert setuptools.__version__ == '78.1.1'; print('setuptools:', setuptools.__version__)" \
    && rm -rf /var/lib/apt/lists/* /root/.cache/pip

# Create dedicated non-root user
RUN groupadd --gid 10001 appgroup \
    && useradd --uid 10001 --gid appgroup --no-create-home \
       --shell /usr/sbin/nologin appuser

COPY --chown=10001:10001 app.py /app/app.py

USER 10001:10001

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=3s --start-period=5s --retries=3 \
  CMD ["python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8080/health', timeout=2)"]

CMD ["python", "/app/app.py"]




