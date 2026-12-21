FROM python:3.12-alpine
WORKDIR /app
COPY . .
RUN adduser -D -u 10004 syspet
USER syspet
EXPOSE 8080
CMD ["python", "server.py"]
