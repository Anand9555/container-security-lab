from http.server import BaseHTTPRequestHandler, HTTPServer
import json


class SecurityLabHandler(BaseHTTPRequestHandler):

    def do_GET(self):
        if self.path == "/health":
            response = {
                "status": "healthy",
                "application": "container-security-lab"
            }
            self.send_response(200)

        elif self.path == "/":
            response = {
                "message": "Welcome to Container Security Lab",
                "owner": "Anand",
                "purpose": "DevSecOps Practical"
            }
            self.send_response(200)

        else:
            response = {
                "error": "Endpoint not found"
            }
            self.send_response(404)

        self.send_header("Content-Type", "application/json")
        self.end_headers()

        self.wfile.write(json.dumps(response).encode())

    def log_message(self, format, *args):
        print(format % args)


if __name__ == "__main__":
    server = HTTPServer(
        ("0.0.0.0", 8080),
        SecurityLabHandler
    )

    print("Application running on port 8080")

    server.serve_forever()