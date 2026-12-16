extends Node
## Sends one mail through a small HTTP JSON API.
##
## The default endpoint takes Resend's shape:
##
##   POST <url>
##   Authorization: Bearer <key>
##   Content-Type: application/json
##   {"from": "...", "to": ["..."], "subject": "...", "text": "..."}
##
## Set another URL for a service with the same shape. The key comes from the
## environment or a server argument, never from a tracked file, and no log line
## holds the key, the body or a reset token.

const DEFAULT_URL := "https://api.resend.com/emails"

var url := DEFAULT_URL
var key := ""
var from := ""
## Lines this sender adds. Never hold the key, the body or a token.
var log: Array = []
## A test replaces this to catch a mail instead of using the network.
var send_hook := Callable()


## True when a real sender is set up: the key and the from address are present.
func ready_to_send() -> bool:
	return not key.is_empty() and not from.is_empty() and not url.is_empty()


func build_payload(to: String, subject: String, body: String) -> Dictionary:
	return {"from": from, "to": [to], "subject": subject, "text": body}


## Starts one mail. Returns true when the request was queued or the hook took
## it. A send that fails later adds a line to `log`, never the key or the body.
func send(to: String, subject: String, body: String) -> bool:
	if send_hook.is_valid():
		return bool(send_hook.call(to, subject, body))
	if not ready_to_send() or not is_inside_tree():
		return false
	var req := HTTPRequest.new()
	add_child(req)
	req.request_completed.connect(_on_done.bind(req))
	var headers := PackedStringArray(
		["Authorization: Bearer " + key, "Content-Type: application/json"]
	)
	var data := JSON.stringify(build_payload(to, subject, body))
	var err := req.request(url, headers, HTTPClient.METHOD_POST, data)
	if err != OK:
		req.queue_free()
		_note("mail failed: request " + str(err))
		return false
	return true


func _on_done(
	result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray, req: HTTPRequest
) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300:
		_note("mail sent")
	else:
		_note("mail failed: code " + str(code))
	req.queue_free()


func _note(line: String) -> void:
	log.append(line)
	print(line)
