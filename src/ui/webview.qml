import QtQuick
import Konvergo 1.0
import QtWebEngine
import QtWebChannel
import QtQuick.Window
import QtQuick.Controls
import Qt.labs.platform as Labs

Window
{
  id: mainWindow
  title: "Jellyfin Desktop"
  objectName: "mainWindow"
  width: 1280
  height: 720
  minimumWidth: 213
  minimumHeight: 120
  visible: true
  color: "#000000"

  // Properties previously from KonvergoWindow
  property bool webDesktopMode: true
  property bool showDebugLayer: false
  property string debugInfo: ""
  property string videoInfo: ""
  property string webUrl: ""

  property bool showSystemTrayIcon: webDesktopMode && components.system.isWindows &&
                                    components.settings.windowsTrayIcon


  // Native gesture preferences are mirrored to QSettings by EventFilter.
  property bool yjSettingsReady: false
  property bool yjSettingsOpen: false
  property bool yj_enabled: true
  property bool yj_feedback: true
  property bool yj_mouseDrag: false
  property bool yj_touchSwipe: true
  property bool yj_brightness: true
  property bool yj_centerPause: true
  property int yj_seekSeconds: 10
  property int yj_swipeSeconds: 90
  property int yj_hudMs: 850
  onYjSettingsOpenChanged: if (yjSettingsOpen) gestureSettingsDialog.open()
  Dialog {
    id: gestureSettingsDialog
    parent: Overlay.overlay
    anchors.centerIn: parent
    modal: true
    focus: true
    title: "YJellyfin · 手势与播放控制"
    standardButtons: Dialog.Close
    width: Math.min(480, mainWindow.width - 32)
    onClosed: mainWindow.yjSettingsOpen = false
    background: Rectangle { color: "#24272c"; radius: 12; border.color: "#565b64" }
    contentItem: Flickable {
      implicitHeight: Math.min(480, settingsColumn.implicitHeight)
      contentHeight: settingsColumn.implicitHeight
      clip: true
      Column {
        id: settingsColumn
        width: gestureSettingsDialog.availableWidth
        spacing: 9
        Label { text: "播放时生效；底部 20% 保留给原生进度条"; color: "#cccccc"; wrapMode: Text.Wrap; width: parent.width }
        CheckBox { text: "启用手势"; checked: mainWindow.yj_enabled; onToggled: mainWindow.yj_enabled = checked }
        CheckBox { text: "显示简洁操作提示"; checked: mainWindow.yj_feedback; onToggled: mainWindow.yj_feedback = checked }
        CheckBox { text: "启用触屏滑动"; checked: mainWindow.yj_touchSwipe; onToggled: mainWindow.yj_touchSwipe = checked }
        CheckBox { text: "启用 Alt + 鼠标左键拖动"; checked: mainWindow.yj_mouseDrag; onToggled: mainWindow.yj_mouseDrag = checked }
        CheckBox { text: "左侧上下滑动调整视频亮度"; checked: mainWindow.yj_brightness; onToggled: mainWindow.yj_brightness = checked }
        CheckBox { text: "中间双击由 Jellyfin 网页播放器处理"; checked: mainWindow.yj_centerPause; onToggled: mainWindow.yj_centerPause = checked }
        Row {
          spacing: 12
          Label { text: "左右双击跳转（秒）"; color: "white"; anchors.verticalCenter: parent.verticalCenter }
          SpinBox { from: 1; to: 120; value: mainWindow.yj_seekSeconds; onValueModified: mainWindow.yj_seekSeconds = value }
        }
        Row {
          spacing: 12
          Label { text: "横向全屏滑动跨度（秒）"; color: "white"; anchors.verticalCenter: parent.verticalCenter }
          SpinBox { from: 10; to: 600; stepSize: 10; value: mainWindow.yj_swipeSeconds; onValueModified: mainWindow.yj_swipeSeconds = value }
        }
        Row {
          spacing: 12
          Label { text: "提示持续时间（毫秒）"; color: "white"; anchors.verticalCenter: parent.verticalCenter }
          SpinBox { from: 300; to: 3000; stepSize: 100; value: mainWindow.yj_hudMs; onValueModified: mainWindow.yj_hudMs = value }
        }
        Label { text: "Ctrl+Alt+S 打开设置 · Ctrl+Alt+G 启用/关闭手势"; color: "#b8c5d7"; wrapMode: Text.Wrap; width: parent.width }
      }
    }
  }

  // Non-interactive gesture HUD. Never steals mouse input.
  property string gestureFeedback: ""
  Timer {
    id: gestureFeedbackTimer
    interval: mainWindow.yj_hudMs
    repeat: false
    onTriggered: mainWindow.gestureFeedback = ""
  }
  onGestureFeedbackChanged: {
    if (gestureFeedback.length > 0) gestureFeedbackTimer.restart()
  }
  Rectangle {
    id: gestureHud
    z: 9999
    anchors.horizontalCenter: parent.horizontalCenter
    anchors.verticalCenter: parent.verticalCenter
    width: gestureHudText.implicitWidth + 40
    height: 54
    radius: 12
    color: "#B8000000"
    visible: mainWindow.gestureFeedback.length > 0
    enabled: false
    Text {
      id: gestureHudText
      anchors.centerIn: parent
      text: mainWindow.gestureFeedback
      color: "white"
      font.pixelSize: 18
      font.family: "Microsoft YaHei UI"
    }
  }


  property bool yjQualityOpen: false
  property string yjQualityPreset: "enhanced"
  onYjQualityOpenChanged: if (yjQualityOpen) {
    yjQualityPreset = components.player.videoQualitySetting("preset")
    qualityDialog.open()
  }
  Dialog {
    id: qualityDialog
    parent: Overlay.overlay
    anchors.centerIn: parent
    width: Math.min(460, mainWindow.width - 32)
    modal: true
    focus: true
    title: "YJellyfin · 视频画质"
    standardButtons: Dialog.Close
    onClosed: mainWindow.yjQualityOpen = false
    background: Rectangle { color: "#24272c"; radius: 12; border.color: "#565b64" }
    contentItem: Flickable {
      implicitHeight: Math.min(420, qualityColumn.implicitHeight)
      contentHeight: qualityColumn.implicitHeight
      clip: true
      Column {
        id: qualityColumn
        width: qualityDialog.availableWidth
        spacing: 12
        Label { text: "默认高清增强；修改后立即应用到当前视频"; color: "#dddddd"; wrapMode: Text.Wrap; width: parent.width }
        ComboBox {
          id: qualityPresetCombo
          width: parent.width
          model: ["原始画质", "高清增强", "影院画质", "自定义"]
          currentIndex: Math.max(0, ["original","enhanced","cinema","custom"].indexOf(mainWindow.yjQualityPreset))
          onActivated: function(index) {
            const preset = ["original","enhanced","cinema","custom"][index]
            mainWindow.yjQualityPreset = preset
            components.player.setVideoQualitySetting("preset", preset)
          }
        }
        CheckBox {
          text: "GPU 兼容模式（使用轻量缩放，降低 GPU 负载）"
          checked: components.player.videoQualitySetting("safeGpu")
          onToggled: components.player.setVideoQualitySetting("safeGpu", checked)
        }
        Label { text: "自定义参数（仅在自定义模式生效）"; color: "white"; visible: mainWindow.yjQualityPreset === "custom" }
        ComboBox {
          width: parent.width
          visible: mainWindow.yjQualityPreset === "custom"
          model: ["bilinear", "spline36", "lanczos", "ewa_lanczos", "ewa_lanczossharp"]
          currentIndex: Math.max(0, model.indexOf(components.player.videoQualitySetting("scale")))
          onActivated: function(index) { components.player.setVideoQualitySetting("scale", model[index]) }
        }
        Row {
          visible: mainWindow.yjQualityPreset === "custom"
          spacing: 8
          Label { text: "锐化"; color: "white"; anchors.verticalCenter: parent.verticalCenter }
          Slider {
            from: 0; to: 1; stepSize: 0.05
            value: Number(components.player.videoQualitySetting("sharpen"))
            onMoved: components.player.setVideoQualitySetting("sharpen", value)
          }
        }
        ComboBox {
          width: parent.width
          visible: mainWindow.yjQualityPreset === "custom"
          model: ["auto", "bt.2390", "mobius"]
          currentIndex: Math.max(0, model.indexOf(components.player.videoQualitySetting("toneMapping")))
          onActivated: function(index) { components.player.setVideoQualitySetting("toneMapping", model[index]) }
        }
        CheckBox {
          visible: mainWindow.yjQualityPreset === "custom"
          text: "HDR 峰值计算"
          checked: components.player.videoQualitySetting("hdrPeak")
          onToggled: components.player.setVideoQualitySetting("hdrPeak", checked)
        }
        CheckBox {
          visible: mainWindow.yjQualityPreset === "custom"
          text: "去色带"
          checked: components.player.videoQualitySetting("deband")
          onToggled: components.player.setVideoQualitySetting("deband", checked)
        }
        Label {
          text: "快捷键 Ctrl+Alt+Q。画质无法恢复被转码丢失的细节。"
          width: parent.width; wrapMode: Text.Wrap; color: "#b8c5d7"
        }
      }
    }
  }

  signal reloadWebClient()

  Component.onCompleted: {
    if (components && components.settings) {
      webUrl = components.settings.getWebClientUrl(webDesktopMode)
    }
  }

  onClosing: function(close) {
    if (showSystemTrayIcon) {
      // Minimize to tray on close.
      close.accepted = false
      mainWindow.hide()
    }
  }

  function toggleFullscreen() {
    visibility = (visibility === Window.FullScreen) ? Window.Windowed : Window.FullScreen
  }

  function toggleDebug() {
    showDebugLayer = !showDebugLayer
  }

  function setFullScreen(enable) {
    visibility = enable ? Window.FullScreen : Window.Windowed
  }

  function minimizeWindow() {
    if (visibility !== Window.FullScreen)
      visibility = Window.Minimized
  }

  function restoreWindow() {
    mainWindow.show()
    mainWindow.raise()
    mainWindow.requestActivate()
  }

  function runWebAction(action)
  {
    if (mainWindow.webDesktopMode)
      web.triggerWebAction(action)
  }

  Action
  {
    enabled: mainWindow.webDesktopMode
    shortcut:
    {
      if (components.system.isMacos) return "Ctrl+Meta+F"
      return "F11"
    }
    onTriggered: mainWindow.toggleFullscreen()
  }

  Action
  {
    shortcut: "Alt+Return"
    enabled:
    {
      if (mainWindow.webDesktopMode && components.system.isWindows)
        return true;
      return false;
    }
    onTriggered: mainWindow.toggleFullscreen()
  }

  Action
  {
    enabled:
    {
      if (mainWindow.webDesktopMode
          && mainWindow.visibility === Window.FullScreen
          && components.player.isVideoWindowVisible())
        return true;
      return false;
    }
    shortcut: "Escape"
    onTriggered: components.window.setFullScreen(false)
  }

  Action
  {
    enabled: mainWindow.webDesktopMode
    shortcut: StandardKey.Close
    onTriggered: mainWindow.close()
  }

  Action
  {
    enabled: mainWindow.webDesktopMode
    shortcut: {
      if (components.system.isMacos) return "Ctrl+M";
      return "Meta+Down";
    }
    onTriggered: mainWindow.minimizeWindow()
  }

  Action
  {
    enabled: mainWindow.webDesktopMode
    shortcut: components.system.isWindows ? "Ctrl+Q" : StandardKey.Quit
    onTriggered: Qt.quit()
  }

  Action
  {
    shortcut: "Ctrl+Shift+D"
    enabled: mainWindow.webDesktopMode
    onTriggered: mainWindow.toggleDebug()
  }

  Action
  {
    shortcut: StandardKey.Copy
    onTriggered: runWebAction(WebEngineView.Copy)
    id: action_copy
  }

  Action
  {
    shortcut: StandardKey.Cut
    onTriggered: runWebAction(WebEngineView.Cut)
    id: action_cut
  }

  Action
  {
    shortcut: StandardKey.Paste
    onTriggered: runWebAction(WebEngineView.Paste)
    id: action_paste
  }

  Action
  {
    shortcut: StandardKey.SelectAll
    onTriggered: runWebAction(WebEngineView.SelectAll)
    id: action_selectall
  }

  Action
  {
    shortcut: StandardKey.Undo
    onTriggered: runWebAction(WebEngineView.Undo)
    id: action_undo
  }

  Action
  {
    shortcut: StandardKey.Redo
    onTriggered: runWebAction(WebEngineView.Redo)
    id: action_redo
  }

  Action
  {
    shortcut: StandardKey.Back
    onTriggered: runWebAction(WebEngineView.Back)
    id: action_back
  }

  Action
  {
    shortcut: StandardKey.Forward
    onTriggered: runWebAction(WebEngineView.Forward)
    id: action_forward
  }

  Action
  {
    enabled: mainWindow.webDesktopMode
    shortcut: "Ctrl+0"
    onTriggered: web.zoomFactor = 1.0
  }

  WebChannel
  {
    id: webChannelObject
  }

  Binding
  {
    target: web
    property: "zoomFactor"
    value: 1.0
    when: !components.settings.allowBrowserZoom()
  }

  MpvVideoItem
  {
    id: video
    objectName: "video"
    enabled: true

    width: mainWindow.contentItem.width
    height: mainWindow.contentItem.height
    anchors.left: mainWindow.contentItem.left
    anchors.right: mainWindow.contentItem.right
    anchors.top: mainWindow.contentItem.top

    Component.onCompleted: {
      console.log("MpvVideoItem size:", width, "x", height, "visible:", visible)
    }
    onWidthChanged: console.log("MpvVideoItem width changed:", width)
    onHeightChanged: console.log("MpvVideoItem height changed:", height)
  }

  WebEngineView
  {
    id: web
    objectName: "web"
    width: mainWindow.width
    height: mainWindow.height
    z: 100
    backgroundColor: "transparent"

    // this is needed to prevent intermittent(?) black screens when unminizing
    // or resumsing from suspend (linux/{x11/wayland}, possibly others).
    layer.enabled: true

    webChannel: webChannelObject
    settings.errorPageEnabled: false
    settings.localContentCanAccessRemoteUrls: true
    settings.localContentCanAccessFileUrls: true
    settings.allowRunningInsecureContent: true
    settings.playbackRequiresUserGesture: false
    profile.httpUserAgent: components.system.getUserAgent()
    profile.httpCacheType: WebEngineProfile.DiskHttpCache
    url: mainWindow.webUrl
    focus: true
    property string currentHoveredUrl: ""
    onLinkHovered: function(hoveredUrl)
    {
      web.currentHoveredUrl = hoveredUrl;
    }
    profile.persistentCookiesPolicy: WebEngineProfile.AllowPersistentCookies
    profile.offTheRecord: false
    profile.storageName: "JellyfinDesktopStorage"

    Component.onCompleted:
    {
      console.log("WebEngineView size:", width, "x", height, "backgroundColor:", backgroundColor)
      forceActiveFocus()
      mainWindow.reloadWebClient.connect(reload)

      // Handle CSP workaround from C++
      components.system.pageContentReady.connect(function(html, finalUrl, hadCSP) {
        if (hadCSP) {
          console.log("CSP workaround: navigating to", finalUrl);
          web.url = finalUrl;
        }
      })

      var nativeshell =
      {
        sourceCode: components.system.getNativeShellScript(),
        injectionPoint: WebEngineScript.DocumentCreation,
        worldId: WebEngineScript.MainWorld
      }

      web.profile.userScripts.collection = [ nativeshell ];
    }

    // The cross-origin navigation from the bundled find-webclient page to the server web
    // client moves the view to a new renderer process. Like the user script above, the
    // view's transparent background is not always applied to it (e.g. after connecting
    // manually on first launch): the page is then painted opaque white over the mpv video.
    // Changing the color forces Qt WebEngine to send it to the current renderer again.
    // Chromium only accepts fully opaque or fully transparent background colors (anything
    // else hits a CHECK), so go through opaque black, which is the window color anyway.
    function reapplyTransparentBackground()
    {
      web.backgroundColor = "#000000";
      web.backgroundColor = "transparent";
    }

    onRenderProcessPidChanged: function(pid)
    {
      console.log("Render process changed to", pid, "- re-applying transparent background");
      Qt.callLater(reapplyTransparentBackground);
    }

    onLoadingChanged: function(loadingInfo)
    {
      // we use a timer here to switch to the webview since
      // it take a few moments for the webview to render
      // after it has loaded.
      //
      if (loadingInfo.status == WebEngineView.LoadStartedStatus)
      {
        console.log("WebEngineLoadRequest starting: " + loadingInfo.url);
      }
      else if (loadingInfo.status == WebEngineView.LoadSucceededStatus)
      {
        console.log("WebEngineLoadRequest success: " + loadingInfo.url);
        Qt.callLater(reapplyTransparentBackground);
      }
      else if (loadingInfo.status == WebEngineView.LoadFailedStatus)
      {
        console.log("WebEngineLoadRequest failure: " + loadingInfo.url + " error code: " + loadingInfo.errorCode);
        errorLabel.visible = true
        errorLabel.text = "Error loading client, this is bad and should not happen<br>" +
                          "You can try to <a href='reload'>reload</a> or head to our <a href='http://jellyfin.org'>support page</a><br><br>Actual Error: <pre>" +
                          loadingInfo.errorString + " [" + loadingInfo.errorCode + "]</pre><br><br>" +
                          "Provide the <a target='_blank' href='file://"+ components.system.logFilePath + "'>logfile</a> as well."
      }
    }

    onNewWindowRequested:
    {
      if (request.userInitiated)
      {
        console.log("Opening external URL: " + web.currentHoveredUrl)
        components.system.openExternalUrl(web.currentHoveredUrl)
      }
    }

    onFullScreenRequested:
    {
      console.log("Request fullscreen: " + request.toggleOn)
      mainWindow.setFullScreen(request.toggleOn)
      request.accept()
    }

    onJavaScriptConsoleMessage: function(level, message, lineNumber, sourceID)
    {
      components.system.jsLog(level, sourceID + ":" + lineNumber + " " + message);
    }

    onCertificateError: function(error)
    {
      console.log(error.url + " :" + error.description + error.error)
      if (components.settings.ignoreSSLErrors()) {
        error.acceptCertificate()
      }
    }
  }

  Text
  {
    id: errorLabel
    z: 5
    anchors.centerIn: parent
    color: "#999999"
    linkColor: "#a85dc3"
    text: "Generic error"
    font.pixelSize: 32
    font.bold: true
    visible: false
    verticalAlignment: Text.AlignVCenter
    textFormat: Text.StyledText
    onLinkActivated:
    {
      if (url == "reload")
      {
        errorLabel.visible = false
        web.reload()
      }
      else
      {
        Qt.openUrlExternally(url)
      }
    }
  }


  Rectangle
  {
    id: debug
    color: "black"
    z: 10
    anchors.centerIn: parent
    width: parent.width
    height: parent.height
    opacity: 0.7
    visible: mainWindow.showDebugLayer

    Text
    {
      id: debugLabel
      width: (parent.width - 50) / 2
      height: parent.height - 25
      anchors.left: parent.left
      anchors.leftMargin: 64
      anchors.top: parent.top
      anchors.topMargin: 54
      anchors.bottomMargin: 54
      color: "white"
      font.pixelSize: Math.round(height / 65)
      wrapMode: Text.WrapAnywhere

      function windowDebug()
      {
        var dbg = mainWindow.debugInfo + "Window and web\n";
        dbg += "  Window size: " + parent.width + "x" + parent.height + " - " + web.width + "x" + web.height + "\n";
        dbg += "  DevicePixel ratio: " + Screen.devicePixelRatio + "\n";

        return dbg;
      }

      text: windowDebug()
    }

    Text
    {
      id: videoLabel
      width: (parent.width - 50) / 2
      height: parent.height - 25
      anchors.right: parent.right
      anchors.left: debugLabel.right
      anchors.rightMargin: 64
      anchors.top: parent.top
      anchors.topMargin: 54
      anchors.bottomMargin: 54
      color: "white"
      font.pixelSize: Math.round(height / 65)
      wrapMode: Text.WrapAnywhere

      text: mainWindow.videoInfo
    }
  }

  property QtObject webChannel: web.webChannel

  Labs.SystemTrayIcon {
    visible: showSystemTrayIcon
    icon.source: "qrc:/images/icon.png"
    tooltip: "Jellyfin Desktop"

    onActivated: function(reason) {
      if (reason === Labs.SystemTrayIcon.Context) {
        // Right click: open context menu
        contextMenu.open()
        components.window.setCursorVisibility(true)
      } else {
        // All other clicks: restore window
        restoreWindow()
      }
    }

    menu: Labs.Menu {
      id: contextMenu
      Labs.MenuItem {
        text: qsTr("Restore")
        onTriggered: restoreWindow()
      }
      Labs.MenuSeparator {}
      Labs.MenuItem {
        text: qsTr("Quit")
        onTriggered: Qt.quit()
      }
    }
  }
}
