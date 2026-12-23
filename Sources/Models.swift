import SwiftUI
import UIKit

struct AIModel: Identifiable {
    let id: String
    let name: String
    let gb: Double
    var file: String { "Qwen3.5-\(id)-Q4_K_M.gguf" }
    var url: URL { URL(string: "https://huggingface.co/unsloth/Qwen3.5-\(id)-GGUF/resolve/main/\(file)")! }

    static let all = [
        AIModel(id: "9B", name: "Qwen 3.5 9B (best, iPad)", gb: 5.68),
        AIModel(id: "4B", name: "Qwen 3.5 4B (lighter)", gb: 2.74),
        AIModel(id: "2B", name: "Qwen 3.5 2B (iPhone)", gb: 1.28)
    ]
}

/// The only offline-mode network use: a download that starts when you tap Download.
final class ModelStore: NSObject, ObservableObject, URLSessionDownloadDelegate {
    static let shared = ModelStore()

    @Published var selectedID: String {
        didSet { UserDefaults.standard.set(selectedID, forKey: "sahand_info_model_v1") }
    }
    @Published var downloading: String? = nil
    @Published var progress = 0.0
    @Published var message = ""

    private var task: URLSessionDownloadTask?
    private var resume: [String: Data] = [:]
    private lazy var session = URLSession(configuration: .default, delegate: self, delegateQueue: .main)

    override init() {
        // 8 GB devices start on 9B, smaller ones on 2B.
        let big = ProcessInfo.processInfo.physicalMemory > 7_000_000_000
        selectedID = UserDefaults.standard.string(forKey: "sahand_info_model_v1") ?? (big ? "9B" : "2B")
        super.init()
    }

    var selected: AIModel { AIModel.all.first { $0.id == selectedID } ?? AIModel.all[2] }
    var isReady: Bool { isDownloaded(selected) }

    func path(_ model: AIModel) -> URL {
        var folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Models", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
        return folder.appendingPathComponent(model.file)
    }

    func isDownloaded(_ model: AIModel) -> Bool {
        FileManager.default.fileExists(atPath: path(model).path)
    }

    func download(_ model: AIModel) {
        guard downloading == nil else { return }
        downloading = model.id
        progress = 0
        message = "Keep the app open until it finishes."
        UIApplication.shared.isIdleTimerDisabled = true
        if let data = resume.removeValue(forKey: model.id) {
            task = session.downloadTask(withResumeData: data)
        } else {
            task = session.downloadTask(with: model.url)
        }
        task?.taskDescription = model.id
        task?.resume()
    }

    func cancel() {
        task?.cancel(byProducingResumeData: { _ in })
    }

    func delete(_ model: AIModel) {
        try? FileManager.default.removeItem(at: path(model))
        objectWillChange.send()
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
                    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        let gb = AIModel.all.first { $0.id == downloadTask.taskDescription }?.gb ?? 1
        let total = totalBytesExpectedToWrite > 0 ? Double(totalBytesExpectedToWrite) : gb * 1e9
        progress = min(Double(totalBytesWritten) / total, 1)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard let model = AIModel.all.first(where: { $0.id == downloadTask.taskDescription }) else { return }
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
        let size = (try? location.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard (200...299).contains(status), Double(size) > model.gb * 0.9e9 else {
            message = "Download failed (code \(status)). Please try again."
            return
        }
        do {
            try? FileManager.default.removeItem(at: path(model))
            try FileManager.default.moveItem(at: location, to: path(model))
            if !isReady { selectedID = model.id } // use it if the picked one is missing
            message = "\(model.name) is ready."
        } catch {
            message = "Couldn't save the model. Check free storage."
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error as NSError? {
            if let id = task.taskDescription, let data = error.userInfo[NSURLSessionDownloadTaskResumeData] as? Data {
                resume[id] = data
            }
            message = "Download stopped. Tap Download to continue."
        }
        downloading = nil
        UIApplication.shared.isIdleTimerDisabled = false
    }
}

struct ModelSettingsView: View {
    @ObservedObject private var store = ModelStore.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Offline Model")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 14) {
                ForEach(AIModel.all) { model in
                    HStack {
                        Button {
                            store.selectedID = model.id
                        } label: {
                            Label("\(model.name), \(String(format: "%.2f", model.gb)) GB",
                                  systemImage: store.selectedID == model.id ? "checkmark.circle.fill" : "circle")
                                .font(.subheadline)
                        }
                        Spacer()
                        if store.isDownloaded(model) {
                            Button("Delete", role: .destructive) { store.delete(model) }
                        } else if store.downloading == model.id {
                            Button("Stop") { store.cancel() }
                        } else {
                            Button("Download") { store.download(model) }
                                .disabled(store.downloading != nil)
                        }
                    }
                    .buttonStyle(.borderless)
                }
                if store.downloading != nil {
                    ProgressView(value: store.progress)
                }
                Text(store.message.isEmpty ? "Pick a model, then download it. Downloads come from huggingface.co." : store.message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(16)
            .cardBackground()
        }
    }
}
