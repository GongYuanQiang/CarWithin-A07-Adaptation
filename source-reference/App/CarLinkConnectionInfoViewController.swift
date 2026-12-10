import UIKit

/// 在同一个 App 内验证车机侧 CarLink 配对；不启动本机 CarPlay，不需要 MFi 配件身份。
/// 仅在收到协议的认证成功事件后报告配对通过，随后停止会话，不把握手等同于车机出画。
final class CarLinkConnectionInfoViewController: UITableViewController {
    /// 仅车机侧协议认证成功后在主队列回调，供上层结束 BLE 网络交接；不表示 MFi 或视频成功。
    var onAuthenticated: (() -> Void)?
    /// 主队列输出无连接码的测试步骤，接入主界面现有日志；不得拼入输入框内容。
    var onLog: ((String) -> Void)?
    private let info: CarLinkConnectionInfo
    private let protocolQueue = DispatchQueue(label: "qiyuanlink.carlink-pairing-test")
    private lazy var link = CarLinkDirect(queue: protocolQueue)
    private var active = false                    // 由主队列控制，开始后到停止／超时／协议结束期间为 true。
    private var generation = UUID()               // 隔离上一轮已排队但尚未执行的协议和 UI 回调。
    private var deadline: DispatchWorkItem?        // 主队列单调时钟的 60 秒截止任务，完成或取消时撤销。
    private var status = "尚未验证车机侧 CarLink 配对。" {
        didSet { onLog?("[CarLink 配对验证] " + status) }
    }
    private weak var pairingAlert: UIAlertController?
    private var startOnAppearance: Bool              // 网络自动交接只消费一次；普通手动打开仍由按钮开始。

    init(info: CarLinkConnectionInfo, autoStart: Bool = false) {
        self.info = info
        startOnAppearance = autoStart
        super.init(style: .insetGrouped)
    }
    required init?(coder: NSCoder) { fatalError("请使用 init(info:)") }

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "CarLink 连接验证"
        navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .done, target: self, action: #selector(close))
        NotificationCenter.default.addObserver(self, selector: #selector(enteredBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
    }
    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if startOnAppearance {
            startOnAppearance = false
            start()
        }
    }
    deinit {
        deadline?.cancel()
        NotificationCenter.default.removeObserver(self)
        let session = link
        protocolQueue.async { session.stop() }
    }

    @objc private func close() {
        finish("配对验证已停止。")
        dismiss(animated: true)
    }
    @objc private func enteredBackground() {
        if active { finish("已进入后台，配对验证已停止；可返回后重试。") }
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 3 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { [4, 3, 2][section] }
    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        ["本轮网络参数", "验证车机侧配对", "复制诊断信息"][section]
    }
    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        if section == 0 { return "这些参数来自最近一次网络准备，不是车机出画证明。网络改变后请重新建链。" }
        if section == 1 { return "先停止其他投屏会话，车机停在 CarLink 配对页。测试只验证车机连接码，不发送画面；Apple MFi 认证仍由原 CarPlay 流程完成。" }
        return "复制内容不包含 Wi-Fi 口令、六位连接码或 MFi 身份。"
    }
    override func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.numberOfLines = 0
        cell.detailTextLabel?.numberOfLines = 0
        switch indexPath.section {
        case 0:
            cell.textLabel?.text = ["车机网络", "iPhone IP", "车机配对地址", "信道"][indexPath.row]
            cell.detailTextLabel?.text = [info.ssid, info.localAddress, "\(info.headUnitAddress):\(info.pairingPort)", info.channel.map { String($0) } ?? "待核对"][indexPath.row]
        case 1:
            cell.textLabel?.text = [status, "开始配对验证", "停止验证"][indexPath.row]
            if indexPath.row > 0 { cell.textLabel?.textColor = .systemBlue }
        default:
            cell.textLabel?.text = ["复制连接信息与验证结果", "复制车机 IP"][indexPath.row]
            cell.textLabel?.textColor = .systemBlue
        }
        return cell
    }
    override func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        if indexPath.section == 1 {
            if indexPath.row == 1 { start() }
            if indexPath.row == 2 { finish("已停止车机侧配对验证。") }
        } else if indexPath.section == 2 {
            let text = indexPath.row == 0 ? info.summary + "\n验证结果：" + status : info.headUnitAddress
            UIPasteboard.general.setItems([[UIPasteboard.typeAutomatic: text]], options: [
                .localOnly: true, .expirationDate: Date().addingTimeInterval(60)
            ])
            let alert = UIAlertController(title: "已复制", message: "可以粘贴到测试记录中。", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "好", style: .default))
            present(alert, animated: true)
        }
    }

    /// 单轮主动测试，使用已取得的非零端口；不自动重连或反复请求配对码。
    private func start() {
        guard !active else { return }
        guard CarLinkDirect.isAvailable, ReceiverConfiguration.wifiIPv4Address() == info.localAddress else {
            status = "网络地址已改变或当前构建缺少 CarLink 组件，请重新准备网络。"
            tableView.reloadData()
            return
        }
        generation = UUID()
        let token = generation
        active = true
        status = "正在连接车机侧配对端口…"
        onLog?("[CarLink 配对验证] 目标=\(info.headUnitAddress):\(info.pairingPort)，本机=\(info.localAddress)；不启动 MFi 或视频")
        let session = link
        // 不在协议队列读取 UIViewController 状态；端点在主队列确定，取消通过后续 stop 排序处理。
        let headUnitAddress = info.headUnitAddress
        let localAddress = info.localAddress
        let port = info.pairingPort
        protocolQueue.async { [weak self] in
            session.onDiagnostic = { text in
                DispatchQueue.main.async { [weak self] in self?.onLog?(text) }
            }
            session.onState = { text in
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.active, self.generation == token else { return }
                    self.status = text
                    self.tableView.reloadData()
                }
            }
            session.onPairing = { request, id in
                DispatchQueue.main.async { [weak self] in self?.showPairing(request, id: id, token: token) }
            }
            session.onPairingEnded = {
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.generation == token else { return }
                    self.pairingAlert?.dismiss(animated: true)
                }
            }
            session.onAuthenticated = {
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.active, self.generation == token else { return }
                    self.onAuthenticated?()
                    self.finish("车机侧 CarLink 配对已验证；测试会话已停止，尚未验证 MFi、画面或触控。")
                }
            }
            session.onTerminated = {
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.active, self.generation == token else { return }
                    self.deadline?.cancel()
                    self.active = false
                    self.tableView.reloadData()
                }
            }
            session.start(headUnit: headUnitAddress, localIP: localAddress, fps: 30, authPort: port)
        }
        let timeout = DispatchWorkItem { [weak self] in
            guard let self, self.active, self.generation == token else { return }
            self.finish("60 秒内未完成车机侧配对验证，请核对车机等待页面与当前网络。")
        }
        deadline = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 60, execute: timeout)
        tableView.reloadData()
    }

    /// 仅当前轮次接收用户输入；连接码不进入状态、日志或剪贴板。
    private func showPairing(_ request: CarLinkDirect.PairingRequest, id: UUID, token: UUID) {
        guard active, generation == token else { return }
        let needsPIN = request == .pin
        onLog?(needsPIN ? "[CarLink 配对验证] 车机请求连接码，等待用户输入" : "[CarLink 配对验证] 车机请求确认替换已有配对")
        let alert = UIAlertController(title: needsPIN ? "输入车机连接码" : "确认重新配对", message: needsPIN ? "请输入当前车机屏幕上的六位数字。" : "车机请求替换已有配对，请核对后确认。", preferredStyle: .alert)
        let confirm = UIAlertAction(title: "确认", style: .default) { [weak self, weak alert] _ in
            guard let self, self.active, self.generation == token else { return }
            let value = needsPIN ? (alert?.textFields?.first?.text ?? "") : "approve"
            self.onLog?("[CarLink 配对验证] 用户提交配对响应；不记录连接码内容")
            let session = self.link
            self.protocolQueue.async { session.reply(value, to: id) }
        }
        if needsPIN {
            confirm.isEnabled = false
            alert.addTextField { field in
                field.keyboardType = .numberPad
                field.isSecureTextEntry = true
                field.addAction(UIAction { [weak field, weak confirm] _ in
                    let bytes = field?.text?.utf8 ?? "".utf8
                    confirm?.isEnabled = bytes.count == 6 && bytes.allSatisfy { (48...57).contains($0) }
                }, for: .editingChanged)
            }
        }
        alert.addAction(UIAlertAction(title: "取消", style: .cancel) { [weak self] _ in self?.finish("用户取消了车机配对验证。") })
        alert.addAction(confirm)
        pairingAlert = alert
        present(alert, animated: true)
    }

    /// 主队列取消 UI 与截止任务，串行协议队列释放套接字；不移除系统 Wi-Fi 或已保存的车机配对。
    private func finish(_ message: String) {
        active = false
        generation = UUID()
        deadline?.cancel()
        pairingAlert?.dismiss(animated: true)
        pairingAlert = nil
        status = message
        let session = link
        protocolQueue.async { session.stop() }
        if isViewLoaded { tableView.reloadData() }
    }
}
