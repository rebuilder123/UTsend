import socket
import threading
import json
import os
import struct
import pyotherside

PORT = 5050
BUFFER_SIZE = 65536

# В Ubuntu Touch приложению в песочнице разрешено писать в свою папку данных
APP_DATA_DIR = os.path.join(
    os.path.expanduser("~"),
    ".local",
    "share",
    "utsend.rebuilder123",
    "received"
)
os.makedirs(APP_DATA_DIR, exist_ok=True)


class LocalShareBackend:
    def __init__(self):
        self.server = None
        self.server_running = True
        threading.Thread(target=self.server_loop, daemon=True).start()

    def get_local_ip(self):
        try:
            s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            s.connect(("8.8.8.8", 80))
            ip = s.getsockname()[0]
            s.close()
            return ip
        except OSError:
            return "127.0.0.1"

    def get_download_dir(self):
        return APP_DATA_DIR

    def update_status(self, text):
        pyotherside.send("status", text)

    def update_progress(self, value):
        pyotherside.send("progress", value / 100.0)

    def show_alert(self, title, text):
        pyotherside.send("alert", title, text)

    def receive_exactly(self, connection, size):
        data = bytearray()
        while len(data) < size:
            chunk = connection.recv(min(BUFFER_SIZE, size - len(data)))
            if not chunk:
                raise ConnectionError("Connection closed")
            data.extend(chunk)
        return bytes(data)

    def server_loop(self):
        try:
            self.server = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
            self.server.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            self.server.bind(("0.0.0.0", PORT))
            self.server.listen(5)
            self.server.settimeout(1)
            self.update_status("Server running")

            while self.server_running:
                try:
                    connection, address = self.server.accept()
                    threading.Thread(
                        target=self.handle_client,
                        args=(connection, address),
                        daemon=True
                    ).start()
                except socket.timeout:
                    continue
        except OSError as e:
            if self.server_running:
                self.update_status(f"Server error: {e}")

    def handle_client(self, connection, address):
        try:
            with connection:
                header_size = struct.unpack("<I", self.receive_exactly(connection, 4))[0]
                if header_size <= 0 or header_size > 65536:
                    raise ValueError("Invalid header size")

                header = json.loads(self.receive_exactly(connection, header_size))
                filename = os.path.basename(header["filename"])
                filesize = int(header["filesize"])

                if not filename or filesize < 0:
                    raise ValueError("Invalid file information")

                name, extension = os.path.splitext(filename)
                save_path = os.path.join(APP_DATA_DIR, filename)
                counter = 1
                while os.path.exists(save_path):
                    save_path = os.path.join(APP_DATA_DIR, f"{name}_{counter}{extension}")
                    counter += 1

                received = 0
                with open(save_path, "wb") as file:
                    while received < filesize:
                        chunk = connection.recv(min(BUFFER_SIZE, filesize - received))
                        if not chunk:
                            raise ConnectionError("Connection lost")
                        file.write(chunk)
                        received += len(chunk)
                        self.update_progress(received / max(filesize, 1) * 100)

                self.update_status("File successfully received")
                self.show_alert("UTsend", f"File successfully received:\n{filename}")
        except Exception as e:
            self.update_status("File receiving error")
            print("Receiving error:", e)

    def send_file(self, ip, file_url):
        # Убираем префикс file://, если файл пришёл из диалога QML
        path = file_url.replace("file://", "") if file_url.startswith("file://") else file_url
        ip = ip.strip()

        if not path or not os.path.isfile(path):
            self.show_alert("UTsend", "First select a valid file")
            return
        if not ip:
            self.show_alert("UTsend", "Enter recipient IP")
            return

        self.update_progress(0)
        threading.Thread(
            target=self.send_file_thread,
            args=(ip, path),
            daemon=True
        ).start()

    def send_file_thread(self, ip, path):
        filename = os.path.basename(path)
        try:
            filesize = os.path.getsize(path)
            header = json.dumps({
                "filename": filename,
                "filesize": filesize
            }).encode("utf-8")

            self.update_status("Connecting to recipient...")
            with socket.create_connection((ip, PORT), timeout=120) as connection:
                connection.sendall(struct.pack("<I", len(header)) + header)
                sent = 0
                with open(path, "rb") as file:
                    while True:
                        chunk = file.read(BUFFER_SIZE)
                        if not chunk:
                            break
                        connection.sendall(chunk)
                        sent += len(chunk)
                        self.update_progress(sent / max(filesize, 1) * 100)

            self.update_status("File successfully sent")
            self.show_alert("UTsend", f"File successfully sent:\n{filename}")
        except Exception as e:
            self.update_status("File sending error")
            self.show_alert("UTsend", f"File sending error:\n{e}")


backend = LocalShareBackend()

