#!/bin/sh
printf 'HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\n\r\n'
printf 'data: {"choices":[{"delta":{"content":"foo bar"}}]}\n\n'
printf 'data: {"choices":[{"delta":{},"finish_reason":"stop"}]}\n\n'
printf 'data: [DONE]\n\n'
exit 0
