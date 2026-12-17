sub init()
  m.MUX_SDK_VERSION = "2.9.0"
  m.top.id = "mux"
  m.top.functionName = "runBeaconLoop"
  
  ' Store randomMuxViewerId in m scope to avoid rendezvous in task thread
  m.randomMuxViewerId = m.top.randomMuxViewerId
end sub

function runBeaconLoop()
  m.messagePort = _createPort()
  m.observedFields = []
  appInfo = _createAppInfo()

  m.MAX_BEACON_SIZE = 300 'controls size of a single beacon (in events)
  m.MAX_QUEUE_LENGTH = 3600 '1 minute to clean a full queue
  m.BASE_TIME_BETWEEN_BEACONS = 10000
  m.HEARTBEAT_INTERVAL = 10000
  m.POSITION_TIMER_INTERVAL = 250 '250
  m.SEEK_THRESHOLD = 1250 'ms jump in position before a seek is considered'
  m.HTTP_RETRIES = 10 'number of times to reattempt http call'
  m.MAX_VIDEO_POSITION_JUMP = 2000000000

  m.pollTimer = CreateObject("roSGNode", "Timer")
  m.pollTimer.setFields({
    id: "pollTimer",
    repeat: true,
    duration: m.POSITION_TIMER_INTERVAL / 1000
  })

  ' m.heartbeatTimer = m.top.findNode("heartbeatTimer")
  m.heartbeatTimer = CreateObject("roSGNode", "Timer")
  m.heartbeatTimer.id = "heartbeatTimer"
  m.heartbeatTimer.repeat = true
  m.heartbeatTimer.duration = m.HEARTBEAT_INTERVAL / 1000

  m.beaconTimer = CreateObject("roSGNode", "Timer")
  m.beaconTimer.id = "beaconTimer"
  m.beaconTimer.repeat = true
  m.beaconTimer.duration = m.BASE_TIME_BETWEEN_BEACONS / 1000
  m.beaconTimer.control = "start"

  m.httpPort = _createPort()

  useRandomMuxViewerId = false
  if m.randomMuxViewerId <> invalid
    useRandomMuxViewerId = m.randomMuxViewerId
  end if

  m.mxa = muxAnalytics()
  m.mxa.MUX_SDK_VERSION = m.MUX_SDK_VERSION

  Print "[mux-analytics] running task loop"

  systemConfig = {
    MAX_BEACON_SIZE: m.MAX_BEACON_SIZE,
    MAX_QUEUE_LENGTH: m.MAX_QUEUE_LENGTH,
    MAX_VIDEO_POSITION_JUMP: m.MAX_VIDEO_POSITION_JUMP,
    HTTP_RETRIES: m.HTTP_RETRIES,
    BASE_TIME_BETWEEN_BEACONS: m.BASE_TIME_BETWEEN_BEACONS,
    HEARTBEAT_INTERVAL: m.HEARTBEAT_INTERVAL,
    POSITION_TIMER_INTERVAL: m.POSITION_TIMER_INTERVAL,
    SEEK_THRESHOLD: m.SEEK_THRESHOLD,
    USE_RANDOM_MUX_VIEWER_ID: useRandomMuxViewerId
  }
  m.mxa.init(appInfo, systemConfig, m.top.config, m.heartbeatTimer, m.pollTimer, m.httpPort)

  majorVersion = _osMajorVersion(m.mxa.deviceInfo)
  ' ObserveFieldScopedEx is available on Roku OS 12+
  m.scopedExObservation = majorVersion >= 12

  _observeInternalNodeField(m.top, "rafEvent", m.messagePort)

  videoObservation = Invalid
  if m.top.video = Invalid
    videoObservation = _observeInternalNodeField(m.top, "video", m.messagePort)
  else
    _observeVideoNode(m.top.video, m.messagePort, m.mxa, m.top.disableDecoderStats <> true)
  end if

  if m.top.view <> Invalid AND m.top.view <> ""
    m.mxa.videoViewChangeHandler(m.top.view)
  end if
  _observeInternalNodeField(m.top, "view", m.messagePort)

  if m.top.config <> Invalid
    m.mxa.configChangeHandler(m.top.config)
  end if
  _observeInternalNodeField(m.top, "config", m.messagePort)

  if m.top.useRenderStitchedStream <> Invalid
    m.mxa.useRenderStitchedStreamHandler(m.top.useRenderStitchedStream)
  end if
  _observeInternalNodeField(m.top, "useRenderStitchedStream", m.messagePort)

  if m.top.useSSAI <> Invalid
    m.mxa.useSSAIHandler(m.top.useSSAI)
  end if
  _observeInternalNodeField(m.top, "useSSAI", m.messagePort)

  if m.top.disableAutomaticErrorTracking <> Invalid
    m.mxa.disableAutomaticErrorTrackingHandler(m.top.disableAutomaticErrorTracking)
  end if
  _observeInternalNodeField(m.top, "disableAutomaticErrorTracking", m.messagePort)

  if m.top.error <> Invalid
    m.mxa.videoErrorHandler(m.top.error)
  end if
  _observeInternalNodeField(m.top, "error", m.messagePort)

  if m.top.cdn <> Invalid
    m.mxa.cdnChangeHandler(m.top.cdn)
  end if
  _observeInternalNodeField(m.top, "cdn", m.messagePort)

  if m.top.disablePlayheadRebufferTracking <> Invalid
    m.mxa.disablePlayheadRebufferTrackingHandler(m.top.disablePlayheadRebufferTracking)
  end if
  _observeInternalNodeField(m.top, "disablePlayheadRebufferTracking", m.messagePort)

  _observeInternalNodeField(m.top, "rebufferstart", m.messagePort)
  _observeInternalNodeField(m.top, "rebufferend", m.messagePort)

  if m.top.playback_mode <> Invalid
    m.mxa.playbackModeHandler(m.top.playback_mode)
  end if
  _observeInternalNodeField(m.top, "playback_mode", m.messagePort)

  _observeInternalNodeField(m.top, "request", m.messagePort)

  _observeInternalNodeField(m.pollTimer, "fire", m.messagePort)
  _observeInternalNodeField(m.beaconTimer, "fire", m.messagePort)
  _observeInternalNodeField(m.heartbeatTimer, "fire", m.messagePort)

  ' Try to enable network events - these methods are available on Roku OS 10+

  linkEventEnabled = Invalid
  internetEventEnabled = Invalid

  if majorVersion >= 10
    m.mxa.deviceInfo.SetMessagePort(m.messagePort)
    linkEventEnabled = m.mxa.deviceInfo.EnableLinkStatusEvent(true)
    internetEventEnabled = m.mxa.deviceInfo.EnableInternetStatusEvent(true)

    if linkEventEnabled = true AND internetEventEnabled = true
      print "[mux-analytics] Network status events enabled successfully"
      m.mxa._networkEventsSupported = true
    else
      print "[mux-analytics] WARNING: Network event methods returned false, falling back to polling"
      print "[mux-analytics] EnableLinkStatusEvent: " ; linkEventEnabled ; ", EnableInternetStatusEvent: " ; internetEventEnabled
      m.mxa._networkEventsSupported = false
    end if
  else
    print "[mux-analytics] Roku OS " ; majorVersion ; " detected. Network events require OS 10+, using polling instead"
    m.mxa._networkEventsSupported = false
  end if

  ' Track exit on a separate port per Roku's guidance
  m.exitPort = _createPort()
  _observeInternalNodeField(m.top, "exit", m.exitPort)

  running = true
  while running
    exitMsg = m.exitPort.GetMessage()
    httpMsg = m.httpPort.GetMessage()
    msg = wait(30, m.messagePort)
    if exitMsg <> Invalid
      data = exitMsg.getData()
      if data = true
        running = false
      end if
    end if
    if httpMsg <> Invalid
      m.mxa._handleHttpEvent(httpMsg)
    end  if
    if msg <> Invalid
      msgType = type(msg)
      if msgType = "roSGNodeEvent"
        field = msg.getField()
        if m.mxa.isObservedVideoNodeField(field)
          m.mxa.videoNodeFieldChangeHandler(field, msg.getData())
        else if field = "video"
          if m.top.video <> Invalid AND videoObservation <> Invalid
            _removeObservation(videoObservation)
            videoObservation = Invalid
            _observeVideoNode(m.top.video, m.messagePort, m.mxa, m.top.disableDecoderStats <> true)
          end if
        else if field = "config"
          m.mxa.configChangeHandler(msg.getData())
        else if field = "useRenderStitchedStream"
          m.mxa.useRenderStitchedStreamHandler(msg.getData())
        else if field = "useSSAI"
          m.mxa.useSSAIHandler(msg.getData())
        else if field = "disableAutomaticErrorTracking"
          m.mxa.disableAutomaticErrorTrackingHandler(msg.getData())
        else if field = "error"
          m.mxa.videoErrorHandler(msg.getData())
        else if field = "control"
          m.mxa.videoControlChangeHandler(msg.getData())
        else if field = "contentIndex"
          m.mxa.videoContentIndexChangeHandler(msg.getData())
        else if field = "streamingSegment"
          m.mxa.videoStreamingSegmentChangeHandler(msg.getData())
        else if field = "downloadedSegment"
          m.mxa.videoDownloadedSegmentChangeHandler(msg.getData())
        else if field = "decoderStats"
          m.mxa.videoDecoderStatsChangeHandler(msg.getData())
        else if field = "licenseStatus"
          m.mxa.drmLicenseStatusChangeHandler(msg.getData())
        else if field = "view"
          m.mxa.videoViewChangeHandler(msg.getData())
        else if field = "position"
          m.mxa.videoPositionChangeHandler(msg.getData())
        else if field = "rafEvent"
          m.mxa.rafEventHandler(msg)
        else if field = "fire"
          node = msg.getNode()
          if node= "pollTimer"
            m.mxa.pollingIntervalHandler(msg)
          else if node = "beaconTimer"
            m.mxa.beaconIntervalHandler(msg)
          else if node = "heartbeatTimer"
            m.mxa.heartbeatIntervalHandler(msg)
          end if
        else if field = "cdn"
          m.mxa.cdnChangeHandler(msg.getData())
        else if field = "disablePlayheadRebufferTracking"
          m.mxa.disablePlayheadRebufferTrackingHandler(msg.getData())
        else if field = "rebufferstart"
          m.mxa.rebufferStartHandler()
        else if field = "rebufferend"
          m.mxa.rebufferEndHandler()
        else if field = "playback_mode"
          m.mxa.playbackModeHandler(msg.getData())
        else if field = "request"
          m.mxa.requestHandler(msg.getData())
        end if
      else if msgType = "roDeviceInfoEvent"
        m.mxa.networkStatusEventHandler(msg)
      end if
    end if

    ' Check to see if we need to retry
    m.mxa._retryBeacon()
  end while
  m.beaconTimer.control = "stop"
  m.heartbeatTimer.control = "stop"
  m.mxa._Flag_heartbeatTimerRunning = false
  m.pollTimer.control = "stop"

  _unobserveAllFields()

  if m.top.exitType = "soft"
    flush = CreateObject("roTimespan")
    while (NOT m.mxa.isQueueEmpty() OR m.mxa._Flag_beaconRequestInProgress) AND flush.TotalMilliseconds() < 5000
      m.mxa.LIGHT_THE_BEACONS()
      httpMsg = wait(50, m.httpPort)
      if httpMsg <> Invalid then m.mxa._handleHttpEvent(httpMsg)
      m.mxa._retryBeacon()
    end while
  end if

  'video player doesn't reset the playlist field. Has to reset it default to prevent crash on next video play
  if m.top.video <> Invalid AND m.top.video.contentIsPlaylist = true
    m.top.video.content = Invalid
    m.top.video.contentIsPlaylist = false
  end if

  m.top.exit = false

  Print "[mux-analytics] end running task loop"
  return true
end function

function _createConnection(port as Object) as Object
  connection = CreateObject("roUrlTransfer")
  connection.SetPort(port)
  connection.SetCertificatesFile("common:/certs/ca-bundle.crt")
  connection.AddHeader("Content-Type", "application/json")
  connection.AddHeader("Accept", "*/*")
  connection.AddHeader("Expect", "")
  connection.AddHeader("Connection", "keep-alive")
  connection.AddHeader("Accept-Encoding", "gzip, deflate, br")
  connection.EnableEncodings(true)
  return connection
end function

function _createDeviceInfo() as Object
  return CreateObject("roDeviceInfo")
end function

function _createPort() as Object
  return CreateObject("roMessagePort")
end function

function _createByteArray() as Object
  return CreateObject("roByteArray")
end function

function _createAppInfo() as Object
  return CreateObject("roAppInfo")
end function

function _createRegistry() as Object
  return CreateObject("roRegistrySection", "mux")
end function

' Major OS version as an integer, from roDeviceInfo.GetOSVersion().
' Return 0 on OS versions that lack GetOSVersion (9.1 and below).
function _osMajorVersion(deviceInfo as Object) as Integer
  if deviceInfo = Invalid OR FindMemberFunction(deviceInfo, "GetOSVersion") = Invalid
    return 0
  end if
  return Int(Val(deviceInfo.GetOSVersion()["major"]))
end function

' Observe a field on an internal node, delivering changes to the given port.
' When scoped observation is not available (OS <12), the unscoped API is used
' instead. As these are internal nodes, the "nuclear" unobserveField call will
' not impact other components.
' Returns the recorded entry, or Invalid if the field could not be observed.
function _observeInternalNodeField(node as Object, fieldName as String, port as Object) as Dynamic
  return _observeNodeField(node, fieldName, port, true)
end function

' Observe a field on an external node, delivering changes to the given port.
' When scoped observation is not available (OS <12), the observer is allowed to
' leak instead of potentially removing observers belonging to other components.
' This effectively matches the legacy behavior of this component, where field
' observations to the video node were never torn down.
' Returns the recorded entry, or Invalid if the field could not be observed.
function _observeExternalNodeField(node as Object, fieldName as String, port as Object) as Dynamic
  return _observeNodeField(node, fieldName, port, false)
end function

' Utility function for _observeInternalNodeField/_observeExternalNodeField
function _observeNodeField(node as Object, fieldName as String, port as Object, internal as boolean) as Dynamic
  if m.observedFields = Invalid then m.observedFields = []

  if m.scopedExObservation = true
    observed = node.observeFieldScopedEx(fieldName, port)
    scoped = true
  else
    ' observeFieldScoped() is deprecated and could trigger Roku Static Analysis certification warnings
    observed = node.observeField(fieldName, port)
    scoped = false
  end if

  if NOT observed then return Invalid

  entry = { node: node, fieldName: fieldName, scoped: scoped, internal: internal }
  m.observedFields.Push(entry)
  return entry
end function

' Remove an observation returned by _observeNodeField
sub _removeObservation(entry as Object)
  if entry.scoped = true
    entry.node.unobserveFieldScoped(entry.fieldName)
  else if entry.internal = true
    entry.node.unobserveField(entry.fieldName)
  end if

  if m.observedFields = Invalid then return
  for i = m.observedFields.Count() - 1 to 0 step -1
    recorded = m.observedFields[i]
    if recorded.fieldName = entry.fieldName AND recorded.node.isSameNode(entry.node)
      m.observedFields.Delete(i)
    end if
  end for
end sub

' Remove every observation made by _observeNodeField that is still active.
sub _unobserveAllFields()
  if m.observedFields = Invalid then return

  observations = m.observedFields
  m.observedFields = []
  for each entry in observations
    _removeObservation(entry)
  end for
end sub

' Observe all the fields the SDK needs on the video node and run videoAddedHandler.
' The fields in videoNodeFieldsToObserve() are observed first so that none of their
' changes are missed between the snapshot taken by videoAddedHandler and observing.
sub _observeVideoNode(video as Object, port as Object, mxa as Object, observeDecoderStats as Boolean)
  for each fieldName in mxa.videoNodeFieldsToObserve()
    _observeExternalNodeField(video, fieldName, port)
  end for
  mxa.videoAddedHandler(video)
  _observeExternalNodeField(video, "content", port)
  _observeExternalNodeField(video, "control", port)
  _observeExternalNodeField(video, "licenseStatus", port)
  _observeExternalNodeField(video, "contentIndex", port)
  _observeExternalNodeField(video, "downloadedSegment", port)
  _observeExternalNodeField(video, "streamingSegment", port)
  _observeExternalNodeField(video, "position", port)
  if observeDecoderStats AND video.enableDecoderStats <> Invalid
    video.enableDecoderStats = true
    _observeExternalNodeField(video, "decoderStats", port)
  end if
end sub

' Firmware Version Number
' Return 8.01, 9.01, etc if FW 9.1 or less
' Otherwise return 9.2, 9.3, 10.1, etc
function _firmwareVersionNumber(deviceInfo as Object)
  if FindMemberFunction(deviceInfo, "GetOSVersion") = Invalid
    version = deviceInfo.GetVersion().Mid(2,4)
  else
    osVersion = deviceInfo.GetOSVersion()
    version = osVersion["major"] + "." + osVersion["minor"]
  end if
  return version
end function

function _getConnectionType(deviceInfo as Object)
  if deviceInfo = Invalid
    return "no_connection"
  end if

  connectionType = deviceInfo.GetConnectionType()
  if connectionType = Invalid OR connectionType = ""
    return "no_connection"
  end if
  if connectionType = "WiFiConnection"
    return "wifi"
  end if
  if connectionType = "WiredConnection"
    return "wired"
  end if

  return "other"
end function

function _statusToBool(status as Dynamic) as Dynamic
  if status = Invalid then return Invalid
  statusType = Type(status)
  if statusType = "Boolean" OR statusType = "roBoolean"
    return status
  end if
  if statusType = "String" OR statusType = "roString"
    normalized = LCase(status)
    if normalized = "true" OR normalized = "up" OR normalized = "connected" OR normalized = "available"
      return true
    end if
    if normalized = "false" OR normalized = "down" OR normalized = "disconnected" OR normalized = "unavailable"
      return false
    end if
  end if
  return Invalid
end function

function _getEffectiveConnectionType(deviceInfo as Object, internetStatusOverride = Invalid as Dynamic, linkStatusOverride = Invalid as Dynamic) as Dynamic
  baseConnectionType = _getConnectionType(deviceInfo)
  if baseConnectionType = "no_connection"
    return "no_connection"
  end if

  internetStatus = _statusToBool(internetStatusOverride)
  linkStatus = _statusToBool(linkStatusOverride)

  if deviceInfo <> Invalid
    if internetStatus = Invalid AND FindMemberFunction(deviceInfo, "GetInternetStatus") <> Invalid
      internetStatus = _statusToBool(deviceInfo.GetInternetStatus())
    end if
    if linkStatus = Invalid AND FindMemberFunction(deviceInfo, "GetLinkStatus") <> Invalid
      linkStatus = _statusToBool(deviceInfo.GetLinkStatus())
    end if
  end if

  if internetStatus = false
    return "no_connection"
  end if

  if internetStatus = Invalid AND linkStatus = false
    return "no_connection"
  end if

  return baseConnectionType
end function

function muxAnalytics() as Object
  prototype = {}

  prototype.MUX_SDK_VERSION = ""
  prototype.MUX_SDK_NAME = "roku-mux"
  prototype.PLAYER_SOFTWARE_NAME = "RokuSG"
  prototype.MUX_API_VERSION = "2.1" ' 2.1 because of GUIDs for player instance IDs
  prototype.PLAYER_IS_FULLSCREEN = "true"

  prototype.init = sub(appInfo as Object, systemConfig as Object, customerConfig as Object, hbt as Object, pp as Object, hp as Object)
    m.httpPort = hp
    m.connection = _createConnection(m.httpPort)
    m.httpRetries = 5
    m.httpTimeout = 1500
    m.heartbeatTimer = hbt
    m.pollTimer = pp
    m.loggingPrefix = "[mux-analytics] "
    m.DEFAULT_DRY_RUN = false
    m.DEFAULT_DEBUG_EVENTS = "none"
    m.DEFAULT_DEBUG_BEACONS = "none" 'full','partial','none'
    m.DEFAULT_BEACON_URL = "https://img.litix.io"

    manifestDryRun = appInfo.GetValue("mux_dry_run")
    m.manifestBaseUrl = appInfo.GetValue("mux_base_url")
    manifestDebugEvents = appInfo.GetValue("mux_debug_events")
    manifestDebugBeacons = appInfo.GetValue("mux_debug_beacons")

    m.debugEvents = m.DEFAULT_DEBUG_EVENTS
    if manifestDebugEvents <> ""
      if manifestDebugEvents = "full" OR manifestDebugEvents = "partial" OR manifestDebugEvents = "none"
        m.debugEvents = manifestDebugEvents
      end if
    end if

    m.debugBeacons = m.DEFAULT_DEBUG_BEACONS
    if manifestDebugBeacons <> ""
      if manifestDebugBeacons = "full" OR manifestDebugBeacons = "partial" OR manifestDebugBeacons = "none"
        m.debugBeacons = manifestDebugBeacons
      end if
    end if

    m.dryRun = m.DEFAULT_DRY_RUN
    if manifestDryRun <> ""
      if manifestDryRun = "true"
        m.dryRun = true
      else
        m.dryRun = false
      end if
    end if

    m.beaconUrl = m.DEFAULT_BEACON_URL

    if m.manifestBaseUrl <> ""
      m.beaconUrl = m.manifestBaseUrl
    end if

    m.MAX_BEACON_SIZE = systemConfig.MAX_BEACON_SIZE
    m.MAX_QUEUE_LENGTH = systemConfig.MAX_QUEUE_LENGTH
    m.MAX_VIDEO_POSITION_JUMP = systemConfig.MAX_VIDEO_POSITION_JUMP
    m.HTTP_RETRIES = systemConfig.HTTP_RETRIES
    m.BASE_TIME_BETWEEN_BEACONS = systemConfig.BASE_TIME_BETWEEN_BEACONS
    m.HEARTBEAT_INTERVAL = systemConfig.HEARTBEAT_INTERVAL
    m.POSITION_TIMER_INTERVAL = systemConfig.POSITION_TIMER_INTERVAL
    m.SEEK_THRESHOLD = systemConfig.SEEK_THRESHOLD
    m.MAX_API_ENCRYPTION_REQUESTS_PER_VIEW = 5

    if customerConfig <> Invalid
      m._configProperties = customerConfig
    else
      m._configProperties = {}
    end if

    m._eventQueue = []
    m._seekThreshold = m.SEEK_THRESHOLD / 1000

    ' variables
    m._beaconCount = 0
    m._inView = false
    m._playerSequence = 0
    m._startTimestamp = Invalid
    m._viewStartTimestamp = Invalid
    m._playerViewCount = Invalid
    m._viewSequence = Invalid
    m._viewId = Invalid
    m._playerPlayheadTime = Invalid
    m._viewTimeToFirstFrame = Invalid
    m._playerTimeToFirstFrame = Invalid
    m._contentPlaybackTime = Invalid
    m._viewWatchTime = Invalid
    m._viewRebufferCount = Invalid
    m._viewRebufferDuration = Invalid
    m._viewRebufferFrequency! = Invalid
    m._viewRebufferPercentage = Invalid
    m._viewSeekCount = Invalid
    m._viewSeekStartTimeStamp = Invalid
    m._viewSeekDuration = Invalid
    m._viewAdPlayedCount = Invalid
    m._viewPrerollPlayedCount = Invalid
    m._videoSourceFormat = Invalid
    m._audioSourceFormat = Invalid
    m._videoSourceDuration = Invalid
    m._videoCurrentCdn = Invalid
    m._viewPrerollPlayedCount = Invalid
    m._totalAdWatchTime = Invalid
    m._adWatchTime = Invalid
    m._cumulativePlayingTime = Invalid
    m._lastAdResumeTime = Invalid
    ' Specifically means playhead when the video node sent a 'paused' state, not synthetic pause events we trigger
    m._playheadAtLastPause = Invalid

    m._lastSourceWidth = Invalid
    m._lastSourceHeight = Invalid
    m._lastPlayheadPosition = Invalid
    m._lastVideoSegmentBitrate = Invalid
    m._viewMaxUpscalePercentage = Invalid
    m._viewMaxDownscalePercentage = Invalid
    m._viewTotalUpscaling = Invalid
    m._viewTotalDownscaling = Invalid
    m._viewTotalContentPlaybackTime = Invalid
    m._totalBytes = Invalid
    m._totalLoadTime = Invalid
    m._segmentRequestCount = Invalid
    m._segmentRequestFailedCount = Invalid
    m._viewMinRequestThroughput = Invalid
    m._viewAverageRequestThroughput = Invalid
    m._viewRequestCount = Invalid
    m._viewApiEncryptionRequestCount = Invalid

    ' Latency tracking variables
    m._totalLatency = Invalid
    m._requestCompletedCount = Invalid
    m._viewMaxRequestLatency = Invalid
    m._viewAverageRequestLatency = Invalid

    ' Calculate player width and height
    m.deviceInfo = m._getDeviceInfo()
    videoMode = m.deviceInfo.GetVideoMode()
    m._lastPlayerWidth = Val(m._getVideoPlaybackMetric(videoMode, "width"))
    m._lastPlayerHeight = Val(m._getVideoPlaybackMetric(videoMode, "height"))

    ' flags
    m._Flag_lastVideoState = "none"
    m._Flag_isPaused = false
    m._Flag_atLeastOnePlayEventForContent = false
    m._Flag_RebufferingStarted = false
    m._Flag_isSeeking = false
    m._Flag_seekRequested = false
    m._Flag_lastReportedPosition = 0
    m._Flag_FailedAdsErrorSet = false
    m._Flag_useSSAI = false
    m._Flag_automaticErrorTracking = true
    m._Flag_automaticRebufferTracking = true
    m._Flag_adPlaybackActive = false
    m._Flag_rafInAdBreak = false
    m._Flag_deferredContentPlayingAfterAd = false
    m._Flag_suppressNextContentPlayingAfterAd = false

    ' Flags specifically for when renderStitchedStream is used
    m._Flag_useRenderStitchedStream = false
    m._Flag_rssInAdBreak = false
    m._Flag_rssAdEnded = false
    m._Flag_rssContentPlayingAfterAds = false

    ' Keep a copy of the current beacon so we can preserve it if retries are exhausted.
    m._Flag_beaconRequestInProgress = false
    m._beaconInFlight = Invalid

    ' Flag for whether or not to use a random mux viewer ID
    m._Flag_useRandomMuxViewerId = systemConfig.USE_RANDOM_MUX_VIEWER_ID

    ' Flag to track heartbeat timer state to avoid rendezvous
    m._Flag_heartbeatTimerRunning = false

    ' Network monitoring
    m._lastConnectionType = Invalid
    m._networkEventsSupported = false

    ' Generic video node observation
    m._observedVideoNodeFieldValues = Invalid

    ' Text Track Changes
    m._textTrackChangesState = Invalid

    ' Audio Track Changes
    m._audioTrackChangesState = Invalid

    ' kick off analytics
    date = m._getDateTime()
    m._startTimestamp = 0# + date.AsSeconds() * 1000.0#  + date.GetMilliseconds()
    m._playerViewCount = 0
    m._sessionProperties = m._getSessionProperties()
    m._addEventToQueue(m._createEvent("playerready"))
  end sub

  prototype.beaconIntervalHandler = sub(beaconIntervalEvent)
    data = beaconIntervalEvent.getData()
    m.LIGHT_THE_BEACONS()

    ' If network events are not supported, poll network status
    if m._networkEventsSupported = false
      m.networkStatusEventHandler(Invalid)
    end if
  end sub

  ' Handler for roDeviceInfoEvent network status changes (or polling)
  ' event can be Invalid when called from polling
  prototype.networkStatusEventHandler = sub(event as Dynamic)
    eventInternetStatus = Invalid
    eventLinkStatus = Invalid
    if event <> Invalid AND FindMemberFunction(event, "GetInfo") <> Invalid
      eventInfo = event.GetInfo()
      if eventInfo <> Invalid
        if eventInfo.internetStatus <> Invalid
          eventInternetStatus = eventInfo.internetStatus
        end if
        if eventInfo.linkStatus <> Invalid
          eventLinkStatus = eventInfo.linkStatus
        end if
      end if
    end if

    currentConnectionType = _getEffectiveConnectionType(m.deviceInfo, eventInternetStatus, eventLinkStatus)
    ' Check if connection type has changed
    if currentConnectionType <> m._lastConnectionType
      m._fireNetworkChangeEvent(currentConnectionType)
      m._lastConnectionType = currentConnectionType
      ' Update session properties with new connection type
      if m._sessionProperties <> Invalid
        m._sessionProperties.viewer_connection_type = currentConnectionType
      end if
    end if
  end sub

  prototype._fireNetworkChangeEvent = sub(connectionType as Dynamic)
    props = {}
    props.viewer_connection_type = connectionType
    m._addEventToQueue(m._createEvent("networkchange", props))
  end sub

  prototype.heartbeatIntervalHandler = sub(heartbeatIntervalEvent)
    data = heartbeatIntervalEvent.getData()
    if m._Flag_isPaused <> true
      m._addEventToQueue(m._createEvent("hb"))
    end if
  end sub

  prototype.videoAddedHandler = sub(video as Object)
    m._videoProperties = m._getVideoProperties(video)
    m._observedVideoNodeFieldValues = m._getObservedFieldValuesFromVideoNode(video)
    if video.contentIsPlaylist = true
      m._videoContentProperties = m._getVideoContentProperties(video.content.getChild(video.contentIndex))
    else
      m._videoContentProperties = m._getVideoContentProperties(video.content)
    end if
    m.video = video

    ' Initialize player playhead time
    if video <> Invalid AND video.position <> Invalid
      m._playerPlayheadTime = video.position
    else
      m._playerPlayheadTime = 0
    end if

    if video <> Invalid
      maximumPossiblePositionChange = ((video.notificationInterval * 1000) + m.POSITION_TIMER_INTERVAL) / 1000
      if m._seekThreshold < maximumPossiblePositionChange
        m._seekThreshold = maximumPossiblePositionChange
      end if
    end if

    ' check refreshed state(s)
    ' note: to preserve behavior, videoStateChangeHandler is not called until first "state" change message.
    m._checkTextTrackState()
    m._checkAudioTrackState()
  end sub

  ' registry of handler names for observed video node fields (keys ordered alphabetically)
  prototype._videoNodeFieldChangeHandlers = {
    "audioFormat": [],
    "availableAudioTracks": [
      "_checkAudioTrackState",
    ],
    "availableSubtitleTracks": [
      "_checkTextTrackState",
    ],
    "currentAudioTrack": [
      "_checkAudioTrackState",
    ],
    "currentSubtitleTrack": [
      "_checkTextTrackState",
    ],
    "globalCaptionMode": [
      "_checkTextTrackState",
    ],
    "mute": [
      "_checkTextTrackState",
    ],
    "seek": [
      "_seekRequestedHandler",
    ],
    "state": [
      "videoStateChangeHandler",
      "_checkTextTrackState",
      "_checkAudioTrackState",
    ]
  }

  ' returns an associative array with current values for observed video node fields
  prototype._getObservedFieldValuesFromVideoNode = function(video as Object) as Object
    fields = {}
    if video <> Invalid
      for each fieldName in m.videoNodeFieldsToObserve()
        fields[fieldName] = video[fieldName]
      end for
    end if
    return fields
  end function

  ' returns an array of field names to observe on the video node
  prototype.videoNodeFieldsToObserve = function() as Object
    return m._videoNodeFieldChangeHandlers.Keys()
  end function

  ' returns true when the field name is one of those observed
  prototype.isObservedVideoNodeField = function(fieldName as String) as Boolean
    return m._videoNodeFieldChangeHandlers.DoesExist(fieldName)
  end function

  ' returns the current value of the named field or Invalid if observing has not started
  prototype._getObservedVideoNodeField = function(fieldName as String) as Dynamic
    if m._observedVideoNodeFieldValues = Invalid then return Invalid
    return m._observedVideoNodeFieldValues[fieldName]
  end function

  prototype.videoNodeFieldChangeHandler = sub(fieldName as String, value as Dynamic)
    if m._observedVideoNodeFieldValues = Invalid then return

    m._observedVideoNodeFieldValues[fieldName] = value

    handlersToInvoke = m._videoNodeFieldChangeHandlers[fieldName]
    if handlersToInvoke <> Invalid
      for each handler in handlersToInvoke
        m[handler](value)
      end for
    end if
  end sub

  prototype._seekRequestedHandler = sub(value as Dynamic)
    m._Flag_seekRequested = true
  end sub

  prototype.videoPositionChangeHandler = sub(position as Double)
    if position < m.MAX_VIDEO_POSITION_JUMP
      m._playerPlayheadTime = position
    end if
  end sub

  prototype.videoStateChangeHandler = sub(videoState as Dynamic)
    ' this check preserved from the original implementation in runBeaconLoop()
    if videoState = Invalid or type(videoState) <> "roString" then return
    m.video_state = videoState
    previouslyLastReportedPosition = m._Flag_lastReportedPosition
    ' Position is now handled by videoPositionChangeHandler to avoid rendezvous
    ' if m.video.position < m.MAX_VIDEO_POSITION_JUMP
    '   m._playerPlayheadTime = m.video.position
    ' end if
    if m._playerPlayheadTime <> Invalid
      m._Flag_lastReportedPosition = m._playerPlayheadTime
    else if m._Flag_lastReportedPosition = Invalid
      m._Flag_lastReportedPosition = 0
    end if

    ' Need to actually infer seek all the way out here
    if m._Flag_isSeeking <> true
      ' If we've gone backwards at all or forwards by more than the threshold
      if m._playerPlayheadTime <> Invalid AND previouslyLastReportedPosition <> Invalid AND ((m._playerPlayheadTime < previouslyLastReportedPosition) OR (m._playerPlayheadTime > (previouslyLastReportedPosition + m._seekThreshold)))
        if videoState = "buffering"
          m._addEventToQueue(m._createEvent("pause"))
        end if

        if m._playheadAtLastPause <> Invalid
          m._endPlaybackRange(m._playheadAtLastPause)
        end if

        m._addEventToQueue(m._createEvent("seeking"))
        date = m._getDateTime()
        m._viewSeekStartTimeStamp = 0# + date.AsSeconds() * 1000.0#  + date.GetMilliseconds()
        if m._viewSeekCount <> Invalid
          m._viewSeekCount++
        end if
        m._Flag_isSeeking = true
      end if
    end if

    m._Flag_isPaused = (videoState = "paused")

    if videoState = "buffering"
      m._Flag_suppressNextContentPlayingAfterAd = false
      ' Bail out if we aren't supposed to track automatic rebuffer events
      if not m._Flag_automaticRebufferTracking then return

      if m._Flag_atLeastOnePlayEventForContent = true AND m._Flag_isSeeking <> true AND m._Flag_seekRequested <> true
        m._addEventToQueue(m._createEvent("rebufferstart"))
        m._Flag_RebufferingStarted = true
        if m._viewRebufferCount <> Invalid
          m._viewRebufferCount++
          if m._viewWatchTime <> Invalid AND m._viewWatchTime > 0
            m._viewRebufferFrequency! = m._viewRebufferCount / m._viewWatchTime
          end if
        end if
      end if
    else if videoState = "paused"
      m._Flag_suppressNextContentPlayingAfterAd = false
      m._playheadAtLastPause = m._playerPlayheadTime

      m._addEventToQueue(m._createEvent("pause"))
    else if videoState = "playing"
      m._Flag_seekRequested = false
      m._videoProperties = m._getVideoProperties(m.video)

      if m._Flag_lastVideoState = "buffering" and m._Flag_automaticRebufferTracking
        if m._Flag_RebufferingStarted = true

          m._addEventToQueue(m._createEvent("rebufferend"))
          m._Flag_RebufferingStarted = false
        end if
      end if
      
      if m._Flag_isSeeking = true
        date = m._getDateTime()
        now = 0# + date.AsSeconds() * 1000.0# + date.GetMilliseconds()
        seekStartTs = 0#
        if m._viewSeekStartTimeStamp <> Invalid
          seekStartTs = m._viewSeekStartTimeStamp
        end if
        if m._viewSeekDuration <> Invalid
          m._viewSeekDuration = m._viewSeekDuration + (now - seekStartTs)
        end if

        m._addEventToQueue(m._createEvent("seeked"))
        m._Flag_isSeeking = false

        ' We will emit the play from paused states further down if needed
        if m._Flag_lastVideoState <> "paused"
          m._triggerPlayEvent()
        end if
      end if

      if m._Flag_atLeastOnePlayEventForContent = false
        if m._viewTimeToFirstFrame = Invalid
          if m._viewStartTimestamp <> Invalid AND m._viewStartTimestamp <> 0
            date = m._getDateTime()
            now = 0# + date.AsSeconds() * 1000.0# + date.GetMilliseconds()
            m._viewTimeToFirstFrame = now - m._viewStartTimestamp
          end if
        end if
      end if
      if m._isAdPlaybackActive()
        m._Flag_deferredContentPlayingAfterAd = true
      else if m._Flag_suppressNextContentPlayingAfterAd = true
        m._Flag_suppressNextContentPlayingAfterAd = false
        m._Flag_deferredContentPlayingAfterAd = false
      else
        m._Flag_deferredContentPlayingAfterAd = false
        if m._Flag_lastVideoState = "paused"
          m._triggerPlayEvent()
        end if

        m._emitContentPlayingEvent()
      end if

      m._Flag_isSeeking = false
    else if videoState = "stopped"
    else if videoState = "finished"
      ' Only send ended event if it played to completion
      completedStreamInfo = m.video.completedStreamInfo
      if completedStreamInfo <> invalid
        if completedStreamInfo.isFullResult

          m._endPlaybackRange(m._playerPlayheadTime)
          m._addEventToQueue(m._createEvent("ended"))
        end if
      end if
    else if videoState = "error"
      ' Bail out if we aren't supposed to track automatic errors
      if not m._Flag_automaticErrorTracking then return

      errorCode = ""
      errorMessage = ""
      errorContext = ""
      if m.video <> Invalid
        if m.video.errorCode <> Invalid
          errorCode = m.video.errorCode
        end if
        if m.video.errorMsg <> Invalid
          errorMessage = m.video.errorMsg
        end if
        if m.video.errorStr <> Invalid
          errorContext = m.video.errorStr
        end if
      end if
      m._addEventToQueue(m._createEvent("error", {player_error_code: errorCode, player_error_message: errorMessage, player_error_context: errorContext}))
    end if
    m._Flag_lastVideoState = videoState
  end sub

  prototype.drmLicenseStatusChangeHandler = sub(licenseStatus as Object)
    if licenseStatus <> Invalid
      if licenseStatus.keysystem <> Invalid
        m.drmType = licenseStatus.keysystem
      end if
    end if
  end sub

  prototype.videoViewChangeHandler = sub(view as String)
    if view = "end"
      m._endView(true)
    else if view = "start"
      m._startView(true)
    end if
  end sub

  prototype.cdnChangeHandler = sub(cdn as String)
    previousCdn = ""
    if m._videoCurrentCdn <> Invalid
      previousCdn = m._videoCurrentCdn
    end if

    if cdn <> Invalid and cdn <> previousCdn
      m._addEventToQueue(m._createEvent("cdnchange", { video_cdn: cdn, video_previous_cdn: previousCdn }))
      m._videoCurrentCdn = cdn
    end if
  end sub

  ' examine the current presented text track state and potentially send a texttrackchange event
  prototype._checkTextTrackState = sub(_ = Invalid)
    if m._viewId = Invalid then return
    ' values may be stale/inconsistent in these states:
    playbackState = m._getObservedVideoNodeField("state")
    if playbackState = Invalid or playbackState = "none" or playbackState = "buffering" or playbackState = "error"
      return
    end if

    state = m._createTextTrackChangeState()
    if state = Invalid then return

    oldState = m._textTrackChangesState
    if oldState <> Invalid and oldState.presentedSubtitleTrack = state.presentedSubtitleTrack
      if oldState.hasSentEvent = true then return
      state = oldState
    else
      m._textTrackChangesState = state
    end if

    props = m._createTextTrackChangeEventProps(state.presentedSubtitleTrack)
    if props = Invalid then return

    state.hasSentEvent = true
    m._addEventToQueue(m._createEvent("texttrackchange", props))
  end sub

  ' return texttrackchange event state or Invalid if not loaded/ready.
  prototype._createTextTrackChangeState = function() as Object
    captionMode = m._getObservedVideoNodeField("globalCaptionMode")
    if captionMode = Invalid or captionMode = "" then return Invalid

    ' Ignoring other values including "Instant replay":
    captionsAllowed = false
    if captionMode = "On"
      captionsAllowed = true
    else if captionMode = "When mute"
      mute = m._getObservedVideoNodeField("mute")
      if mute = Invalid then return Invalid
      captionsAllowed = mute
    end if

    if not captionsAllowed
      return { presentedSubtitleTrack: Invalid }
    end if

    trackId = m._getObservedVideoNodeField("currentSubtitleTrack")
    if trackId = Invalid or trackId = ""
      return { presentedSubtitleTrack: Invalid }
    end if

    return { presentedSubtitleTrack: trackId }
  end function

  ' return texttrackchange event props based on the provided track or Invalid if not loaded/ready.
  prototype._createTextTrackChangeEventProps = function(trackId as Dynamic) as Object
    if trackId = Invalid or trackId = ""
      return { player_text_track_enabled: false }
    end if

    props = { player_text_track_enabled: true }

    tracks = m._getObservedVideoNodeField("availableSubtitleTracks")
    if tracks = Invalid then tracks = []

    for each track in tracks
      if track.TrackName = trackId
        if track.Description <> Invalid and track.Description <> ""
          props.player_text_track_name = track.Description
        end if
        if track.Language <> Invalid and track.Language <> ""
          props.player_text_track_language = track.Language
        end if
        exit for
      end if
    end for

    return props
  end function

  ' examine the current playing audio track and potentially send an audiotrackchange event
  prototype._checkAudioTrackState = sub(_ = Invalid)
    if m._viewId = Invalid then return
    ' values may be stale/inconsistent in these states:
    playbackState = m._getObservedVideoNodeField("state")
    if playbackState = Invalid or playbackState = "none" or playbackState = "buffering" or playbackState = "error"
      return
    end if

    state = m._createAudioTrackChangeState()
    if state = Invalid then return

    oldState = m._audioTrackChangesState
    if oldState <> Invalid and oldState.presentedAudioTrack = state.presentedAudioTrack
      if oldState.hasSentEvent = true then return
      state = oldState
    else
      m._audioTrackChangesState = state
    end if

    props = m._createAudioTrackChangeEventProps(state.presentedAudioTrack)
    if props = Invalid then return

    state.hasSentEvent = true
    m._addEventToQueue(m._createEvent("audiotrackchange", props))
  end sub

  ' return audiotrackchange event state or Invalid if not loaded/ready.
  prototype._createAudioTrackChangeState = function() as Object
    trackId = m._getObservedVideoNodeField("currentAudioTrack")
    if trackId = Invalid or trackId = ""
      return { presentedAudioTrack: Invalid }
    end if

    return { presentedAudioTrack: trackId }
  end function

  ' return audiotrackchange event props based on the provided track or Invalid if not loaded/ready.
  prototype._createAudioTrackChangeEventProps = function(trackId as Dynamic) as Object
    if trackId = Invalid or trackId = ""
      return { player_audio_track_enabled: false }
    end if

    props = { player_audio_track_enabled: true }

    tracks = m._getObservedVideoNodeField("availableAudioTracks")
    if tracks = Invalid then tracks = []

    for each track in tracks
      if track.Track = trackId
        if track.Name <> Invalid and track.Name <> ""
          props.player_audio_track_name = track.Name
        end if
        if track.Language <> Invalid and track.Language <> ""
          props.player_audio_track_language = track.Language
        end if
        exit for
      end if
    end for

    ' best-effort codec from the currently playing audio format
    audioFormat = m._getObservedVideoNodeField("audioFormat")
    if audioFormat <> Invalid and audioFormat <> "" and audioFormat <> "none" and audioFormat <> "unknown"
      props.player_audio_track_codec = audioFormat
    end if

    return props
  end function

  prototype._triggerPlayEvent = sub()
    if m._isAdPlaybackActive()
      m._Flag_deferredContentPlayingAfterAd = true
      return
    end if

    if m.video <> Invalid
      if m.video.content <> Invalid
        if m.video.contentIsPlaylist
          m._videoContentProperties = m._getVideoContentProperties(m.video.content.getChild(m.video.contentIndex))
        else
          m._videoContentProperties = m._getVideoContentProperties(m.video.content)
        end if
      end if
      m._videoProperties = m._getVideoProperties(m.video)
    end if
    m._addEventToQueue(m._createEvent("play"))
  end sub

  prototype._emitContentPlayingEvent = sub()
    ' if we haven't gotten any playhead updates yet, don't try to start a range
    if m._playerPlayheadTime <> Invalid
      m._startPlaybackRange(m._playerPlayheadTime)
    end if

    m._addEventToQueue(m._createEvent("playing"))

    m._Flag_atLeastOnePlayEventForContent = true
  end sub

  prototype._isAdPlaybackActive = function() as Boolean
    return m._Flag_adPlaybackActive = true OR m._Flag_rafInAdBreak = true OR m._Flag_rssInAdBreak = true
  end function

  prototype._beginAdPlayback = sub()
    m._Flag_adPlaybackActive = true
  end sub

  prototype._endAdPlayback = sub()
    m._Flag_adPlaybackActive = false
    m._emitDeferredContentPlayingAfterAd()
  end sub

  prototype._resetAdPlaybackState = sub()
    m._Flag_adPlaybackActive = false
    m._Flag_rafInAdBreak = false
    m._Flag_deferredContentPlayingAfterAd = false
    m._Flag_suppressNextContentPlayingAfterAd = false
    m._Flag_rssInAdBreak = false
    m._Flag_rssAdEnded = false
    m._lastAdResumeTime = Invalid
  end sub

  prototype._emitDeferredContentPlayingAfterAd = sub()
    if m._Flag_deferredContentPlayingAfterAd <> true
      return
    end if
    if m._isAdPlaybackActive()
      return
    end if

    if m.video_state <> "playing"
      m._Flag_deferredContentPlayingAfterAd = false
      return
    end if

    m._Flag_deferredContentPlayingAfterAd = false
    m._Flag_suppressNextContentPlayingAfterAd = true
    m._Flag_isPaused = false
    m._triggerPlayEvent()
    m._emitContentPlayingEvent()
  end sub

  prototype.videoControlChangeHandler = sub(control as String)
    if control = "play"
      m._startView()
      m._triggerPlayEvent()
    else if control = "stop"
      m._endView()
    end if
  end sub

  prototype.videoContentChangeHandler = sub(videoContent as Object)
    if m._clientOperatedStartAndEnd <> true
      m._endView()
      m._startView()
    end if
  end sub

  prototype.videoContentIndexChangeHandler = sub(contentIndex as integer)
    if contentIndex > 0
      m._addEventToQueue(m._createEvent("ended"))
      m._endView(true)
      m._startView(true)
      m._triggerPlayEvent()
      if m._Flag_atLeastOnePlayEventForContent = false
        if m._viewTimeToFirstFrame = Invalid
          if m._viewStartTimestamp <> Invalid and m._viewStartTimestamp <> 0
            date = m._getDateTime()
            now = 0# + date.AsSeconds() * 1000.0# + date.GetMilliseconds()
            m._viewTimeToFirstFrame = now - m._viewStartTimestamp
          end if
        end if
      end if

      m._startPlaybackRange(m._playerPlayheadTime)
      m._addEventToQueue(m._createEvent("playing"))
    end if
  end sub

  prototype.videoStreamingSegmentChangeHandler = sub(videoSegment as object)
    if videoSegment <> Invalid
      ' For now, we only listen for video or media segments for all of our calculations
      if videoSegment.segType = 0 or videoSegment.segType = 2
        if m._lastPlayerWidth <> Invalid AND m._lastPlayerHeight <> Invalid AND m._lastPlayheadPosition <> Invalid AND m._lastSourceWidth <> Invalid AND m._lastSourceHeight <> Invalid AND videoSegment.segStartTime <> Invalid
          player_playhead_time = Int(videoSegment.segStartTime * 1000)
          if m._lastPlayerWidth >= 0 AND m._lastPlayerHeight >= 0 AND m._lastPlayheadPosition >= 0 AND player_playhead_time >= 0 AND m._lastSourceWidth > 0 AND m._lastSourceHeight > 0
            timeDiff = player_playhead_time - m._lastPlayheadPosition
            scale = m._min(m._lastPlayerWidth / m._lastSourceWidth, m._lastPlayerHeight / m._lastSourceHeight)
            upscale = m._max(0, scale - 1)
            downscale = m._max(0, 1 - scale)
            m._viewMaxUpscalePercentage = m._max(m._viewMaxUpscalePercentage, upscale)
            m._viewMaxDownscalePercentage = m._max(m._viewMaxDownscalePercentage, downscale)
            m._viewTotalContentPlaybackTime = m._safeAdd(m._viewTotalContentPlaybackTime, timeDiff)
            m._viewTotalUpscaling = m._safeAdd(m._viewTotalUpscaling, upscale * timeDiff)
            m._viewTotalDownscaling = m._safeAdd(m._viewTotalDownscaling, downscale * timeDiff)
          end if
        end if
        if videoSegment.width <> Invalid AND videoSegment.height <> Invalid AND videoSegment.segBitrateBps <> Invalid
          if m._lastSourceWidth <> Invalid AND m._lastSourceWidth <> videoSegment.width OR m._lastSourceHeight <> Invalid AND m._lastSourceHeight <> videoSegment.height OR m._lastVideoSegmentBitrate <> Invalid AND m._lastVideoSegmentBitrate <> videoSegment.segBitrateBps
            details = { video_source_width : videoSegment.width, video_source_height : videoSegment.height, video_source_bitrate : videoSegment.segBitrateBps, video_codec: m._videoSourceFormat, video_source_codec: m._videoSourceFormat, video_audio_codec: m._audioSourceFormat }
            m._addEventToQueue(m._createEvent("renditionchange", details))
          end if
        end if
        m._lastSourceWidth = videoSegment.width
        m._lastSourceHeight = videoSegment.height
        m._lastVideoSegmentBitrate = videoSegment.segBitrateBps
        m._lastPlayheadPosition = Int(videoSegment.segStartTime * 1000)
      end if
    end if
  end sub

  prototype.videoDownloadedSegmentChangeHandler = sub(videoSegment as object)
    if m._segmentRequestCount = Invalid then m._segmentRequestCount = 0
    m._segmentRequestCount++
    if videoSegment <> Invalid
      ' Validate that request belongs to current view by comparing timestamps
      ' If request_start < view_start, the request was initiated before the current view started
      ' This means it's a stale request from a previous video during view transitions
      if m._viewStartTimestamp <> Invalid AND videoSegment.downloadDuration <> Invalid
        date = m._getDateTime()
        now = 0# + date.AsSeconds() * 1000.0# + date.GetMilliseconds()
        requestStartTime = now - videoSegment.downloadDuration
        if requestStartTime < m._viewStartTimestamp
          ' Request started before current view - it's from a previous video          
          print "[mux-analytics] DISCARDING stale request from previous view"
          print "  request_start: " + Str(requestStartTime)
          print "  view_start: " + Str(m._viewStartTimestamp)
          print "  difference_ms: " + Str(m._viewStartTimestamp - requestStartTime)
          return
        end if
      end if

      props = {}
      if videoSegment.segType <> Invalid
        if videoSegment.segType = 0
          props.request_type = "media"
        else if videoSegment.segType = 1
          props.request_type = "audio"
        else if videoSegment.segType = 2
          props.request_type = "video"
        else if videoSegment.segType = 3
          props.request_type = "captions"
        end if
      end if
      if videoSegment.segDuration <> Invalid
        props.request_media_duration = videoSegment.segDuration
      end if
      if videoSegment.downloadDuration <> Invalid
        date = m._getDateTime()
        now = 0# + date.AsSeconds() * 1000.0#  + date.GetMilliseconds()
        props.request_response_end = FormatJson(now)
        resultMilliseconds = now - videoSegment.downloadDuration
        props.request_start = FormatJson(resultMilliseconds)
      end if
      if videoSegment.segUrl <> Invalid
        props.request_hostname = m._getHostname(videoSegment.segUrl)
        props.request_url = videoSegment.segUrl
      end if
      if videoSegment.status <> Invalid
        if videoSegment.status = 0
          if videoSegment.segSize <> Invalid
            props.request_bytes_loaded = videoSegment.segSize
          end if
          if videoSegment.width <> Invalid
            props.request_video_width = videoSegment.width
          end if
          if videoSegment.height <> Invalid
            props.request_video_height = videoSegment.height
          end if
          if videoSegment.downloadDuration <> Invalid AND videoSegment.downloadDuration > 0 AND videoSegment.segSize <> Invalid AND videoSegment.segSize > 0
            loadTime = videoSegment.downloadDuration / 1000
            throughput = (videoSegment.segSize * 8) / loadTime ' in bits / sec
            m._totalBytes = m._safeAdd(m._totalBytes, videoSegment.segSize)
            m._totalLoadTime = m._safeAdd(m._totalLoadTime, loadTime)
            if m._viewMinRequestThroughput = Invalid
              m._viewMinRequestThroughput = throughput
            else
              m._viewMinRequestThroughput = m._min(m._viewMinRequestThroughput, throughput)
            end if
            m._viewAverageRequestThroughput = (m._totalBytes * 8) / m._totalLoadTime
            m._viewRequestCount = m._segmentRequestCount
          end if
          m._addEventToQueue(m._createEvent("requestcompleted", props))
        else
          if m._segmentRequestFailedCount = Invalid then m._segmentRequestFailedCount = 0
          m._segmentRequestFailedCount++
          props.view_request_failed_count = m._segmentRequestFailedCount
          m._addEventToQueue(m._createEvent("requestfailed", props))
        end if
      end if
    end if
  end sub

  prototype.videoDecoderStatsChangeHandler = sub(decoderStats as Object)
    if decoderStats <> Invalid
      if decoderStats.frameDropCount <> Invalid
        m.droppedFrames = decoderStats.frameDropCount
      end if
    end if
  end sub

  prototype.configChangeHandler = sub(config as Object)
    ' convert property_key to env_key
    if config.property_key <> Invalid and config.property_key <> ""
      print "[mux-analytics] warning: 'property_key' is deprecated. Please use 'env_key' instead."
      config.env_key = config.property_key
      config.Delete("property_key")
    end if
    if config.beaconCollectionDomain <> Invalid AND config.beaconCollectionDomain <> ""
      m.beaconUrl = "https://" + config.beaconCollectionDomain
    else if config.env_key <> Invalid AND config.env_key <> ""
      m.beaconUrl = m._createBeaconUrl(config.env_key)
    end if

    m._configProperties = config
  end sub

  prototype.useRenderStitchedStreamHandler = sub(useRenderStitchedStream as Boolean)
    if useRenderStitchedStream <> Invalid
      m._Flag_useRenderStitchedStream = useRenderStitchedStream
    end if
  end sub

  prototype.useSSAIHandler = sub(useSSAI as Boolean)
    if useSSAI <> Invalid
      m._Flag_useSSAI = useSSAI
    end if
  end sub

  prototype.disableAutomaticErrorTrackingHandler = sub(disableAutomaticErrorTracking as Boolean)
    if disableAutomaticErrorTracking <> Invalid
      m._Flag_automaticErrorTracking = (not disableAutomaticErrorTracking)
    end if
  end sub

  prototype.videoErrorHandler = sub(error as Object)
    errorCode = "0"
    errorMessage = "Unknown"
    errorContext = "No additional information"
    errorSeverity = "fatal"
    isBusinessException = false
    if error <> Invalid
      if error.errorCode <> Invalid
        errorCode = error.errorCode
      end if
      if error.player_error_code <> Invalid
        errorCode = error.player_error_code
      end if

      if error.errorMsg <> Invalid
        errorMessage = error.errorMsg
      end if
      if error.errorMessage <> Invalid
        errorMessage = error.errorMessage
      end if
      if error.player_error_message <> Invalid
        errorMessage = error.player_error_message
      end if
      ' legacy support for a typo
      if error.player_error_messsage <> Invalid
        errorMessage = error.player_error_message
      end if

      if error.errorContext <> Invalid
        errorContext = error.errorContext
      end if
      if error.player_error_context <> Invalid
        errorContext = error.player_error_context
      end if

      if error.errorSeverity <> Invalid
        if error.errorSeverity = "warning"
          errorSeverity = "warning"
        end if
      end if
      if error.player_error_severity <> Invalid
        if error.player_error_severity = "warning"
          errorSeverity = "warning"
        end if
      end if

      if error.isBusinessException <> Invalid
        isBusinessException = error.isBusinessException
      end if
      if error.player_error_business_exception <> Invalid
        isBusinessException = error.player_error_business_exception
      end if
    end if
    m._addEventToQueue(m._createEvent("error", {player_error_code: errorCode, player_error_message:errorMessage, player_error_context:errorContext, player_error_severity:errorSeverity, player_error_business_exception:isBusinessException}))
  end sub

  prototype.disablePlayheadRebufferTrackingHandler = sub(disablePlayheadRebufferTracking as Boolean)
    if disablePlayheadRebufferTracking <> Invalid
      m._Flag_automaticRebufferTracking = (not disablePlayheadRebufferTracking)
    end if
  end sub

  prototype.rebufferStartHandler = sub()
    m._addEventToQueue(m._createEvent("rebufferstart"))
    if m._Flag_RebufferingStarted = true then return
    m._Flag_RebufferingStarted = true
    if m._viewRebufferCount <> Invalid
      m._viewRebufferCount++
      if m._viewWatchTime <> Invalid AND m._viewWatchTime > 0
        m._viewRebufferFrequency! = m._viewRebufferCount / m._viewWatchTime
      end if
    end if
  end sub

  prototype.rebufferEndHandler = sub()
    m._addEventToQueue(m._createEvent("rebufferend"))
    m._Flag_RebufferingStarted = false
  end sub

  prototype.playbackModeHandler = sub(playbackMode as Object)
    props = {}

    if playbackMode.player_playback_mode = Invalid
      print "[mux-analytics] warning: playback_mode player_playback_mode property not set."
      return
    end if
    props.player_playback_mode = playbackMode.player_playback_mode
    ' Remember the playback mode for future events in the config
    if m._configProperties <> Invalid
      m._configProperties.player_playback_mode = playbackMode.player_playback_mode
    end if

    if playbackMode.player_playback_mode_data <> Invalid
      ' ParseJson returns invalid if provided string is not parse-able JSON
      parsedData = ParseJson(playbackMode.player_playback_mode_data)
      if parsedData = Invalid
        print "[mux-analytics] warning: player_playback_mode_data is not valid JSON"
        return
      end if
      props.player_playback_mode_data = playbackMode.player_playback_mode_data
    end if

    props.view_playing_time_ms_cumulative = m._cumulativePlayingTime
    props.ad_playing_time_ms_cumulative = m._totalAdWatchTime

    m._addEventToQueue(m._createEvent("playbackmodechange", props))
  end sub

  prototype.requestHandler = sub(message as Object)
    ' Require type field as it becomes the event type (e property)
    if message.type = Invalid
      print "[mux-analytics] warning: request handler called without required 'type' field"
      return
    end if

    requestVariant = message.type

    ' Used for throughput and latency metrics
    requestStartNum = 0
    responseStartNum = Invalid
    responseEndNum = 0
    bytesLoaded = Invalid

    props = {}
    if message.request_start <> Invalid
      props.request_start = message.request_start
      msgType = Type(message.request_start)
      if msgType = "roString" OR msgType = "String"
        ' String: set in props but don't use for calculations
        print "[mux-analytics] warning: request_start received as string, only numeric values are supported for metric calculations"
      else
        ' Number: use for calculations and convert to string for props
        requestStartNum = message.request_start
      end if
    end if
    if message.request_hostname <> Invalid
      props.request_hostname = message.request_hostname
    end if
    if message.request_type <> Invalid
      props.request_type = message.request_type
    end if
    if message.request_id <> Invalid 
      props.request_id = message.request_id
    end if

    if requestVariant = "completed"
      if message.request_bytes_loaded <> Invalid
        props.request_bytes_loaded = message.request_bytes_loaded
        bytesLoaded = message.request_bytes_loaded
      end if
      if message.request_response_start <> Invalid
        props.request_response_start = message.request_response_start
        msgType = Type(message.request_response_start)
        if msgType = "roString" OR msgType = "String"
          ' String: set in props but don't use for calculations
          print "[mux-analytics] warning: request_response_start received as string, only numeric values are supported for metric calculations"
        else
          ' Number: use for calculations and convert to string for props
          responseStartNum = message.request_response_start
        end if
      end if
      if message.request_response_end <> Invalid
        props.request_response_end = message.request_response_end
        msgType = Type(message.request_response_end)
        if msgType = "roString" OR msgType = "String"
          ' String: set in props but don't use for calculations
          print "[mux-analytics] warning: request_response_end received as string, only numeric values are supported for metric calculations"
        else
          ' Number: use for calculations and convert to string for props
          responseEndNum = message.request_response_end
        end if
      end if
      if message.request_url <> Invalid
        props.request_url = message.request_url
      end if
      if message.request_labeled_bitrate <> Invalid
        props.request_labeled_bitrate = message.request_labeled_bitrate
      end if
      if message.request_response_headers <> Invalid
        props.request_response_headers = message.request_response_headers
      end if
      if message.request_media_duration <> Invalid
        props.request_media_duration = message.request_media_duration
      end if
      if message.request_video_width <> Invalid
        props.request_video_width = message.request_video_width
      end if
      if message.request_video_height <> Invalid
        props.request_video_height = message.request_video_height
      end if
      ' Calculate request_duration for api and encryption request types
      ' Limit api/encryption requestcompleted events per view to prevent abuse
      if props.request_type <> Invalid AND (props.request_type = "api" OR props.request_type = "encryption")
        if m._viewApiEncryptionRequestCount = Invalid then m._viewApiEncryptionRequestCount = 0
        if m._viewApiEncryptionRequestCount >= m.MAX_API_ENCRYPTION_REQUESTS_PER_VIEW
          ' Drop event if limit exceeded
          return
        end if
        m._viewApiEncryptionRequestCount++
        if props.request_start <> Invalid AND props.request_response_end <> Invalid
          duration = responseEndNum - requestStartNum
          props.request_duration = duration
        end if
      end if

      latency = Invalid  
      loadTime = Invalid

      if responseStartNum <> Invalid
        latency = responseStartNum - requestStartNum
        loadTime = responseEndNum - responseStartNum
      else
        loadTime = responseEndNum - requestStartNum
      end if

      if loadTime > 0 AND bytesLoaded <> Invalid AND bytesLoaded > 0
        throughput = (bytesLoaded / loadTime) * 8000  ' in bits/sec

        if m._requestCompletedCount = Invalid
          m._requestCompletedCount = 0
        end if

        m._requestCompletedCount++
        m._totalBytes = m._safeAdd(m._totalBytes, bytesLoaded)
        m._totalLoadTime = m._safeAdd(m._totalLoadTime, loadTime)

        if m._viewMinRequestThroughput = Invalid
          m._viewMinRequestThroughput = throughput
        else
          m._viewMinRequestThroughput = m._min(m._viewMinRequestThroughput, throughput)
        end if
        
        m._viewAverageRequestThroughput = (m._totalBytes / m._totalLoadTime) * 8000

        ' if we have latency data, then let's add these metrics
        if latency <> Invalid AND latency > 0
          m._totalLatency = m._safeAdd(m._totalLatency, latency)

          if m._viewMaxRequestLatency = Invalid
            m._viewMaxRequestLatency = latency
          else
            m._viewMaxRequestLatency = m._max(m._viewMaxRequestLatency, latency)
          end if

          m._viewAverageRequestLatency = m._totalLatency / m._requestCompletedCount
        end if

      end if

      m._addEventToQueue(m._createEvent("requestcompleted", props))
    else if requestVariant = "failed"
      if message.request_url <> Invalid
        props.request_url = message.request_url
      end if
      if message.request_error <> Invalid
        props.request_error = message.request_error
      end if
      if message.request_error_code <> Invalid
        props.request_error_code = message.request_error_code
      end if
      if message.request_error_text <> Invalid
        props.request_error_text = message.request_error_text
      end if
      m._addEventToQueue(m._createEvent("requestfailed", props))
    else if requestVariant = "canceled"
      m._addEventToQueue(m._createEvent("requestcanceled", props))
    end if
  end sub

  prototype.rafEventHandler = sub(rafEvent)
    data = rafEvent.getData()
    eventType = data.eventType
    obj = data.obj
    ctx = data.ctx

    ' Only pull the pieces of data we care about
    ' Previous instructions passed the full adIface in, which has a circular reference in some cases
    adMetadata = {}
    ' copy over the `mux` object so we can pull the values later
    adMetadata.mux = {}
    if ctx.mux <> Invalid
      adMetadata.mux = ctx.mux
    end if
    if obj <> Invalid
      if obj.adurl <> Invalid
        adMetadata.adTagUrl = obj.adurl
      end if
    end if

    m._advertProperties = {}

    ' Special case to handle if `renderStitchedStream` is used or not
    if m._Flag_useRenderStitchedStream = true
      m._renderStitchedStreamRafEventHandler(eventType, ctx, adMetadata)
    else
      m._rafEventHandler(eventType, ctx, adMetadata)
    end if
  end sub

  prototype._rafEventhandler = sub(eventType, ctx, adMetadata)
    date = m._getDateTime()
    now = 0# + date.AsSeconds() * 1000.0# + date.GetMilliseconds()

    ' If we're handling ad events, we'll need these eventually, so guarantee they're initialized
    if m._adWatchTime = Invalid
      m._adWatchTime = 0
    end if
    if m._totalAdWatchTime = Invalid
      m._totalAdWatchTime = 0
    end if

    m._Flag_isPaused = (eventType = "Pause")
    if eventType = "PodStart"
      m._Flag_rafInAdBreak = true
      m._advertProperties = m._getAdvertProperties(adMetadata)
      m._addEventToQueue(m._createEvent("adbreakstart"))
      ' In the case that this is SSAI, we need to signal an adplay and adplaying event
      if m._Flag_useSSAI = true
        m._beginAdPlayback()
        m._lastAdResumeTime = now
        m._addEventToQueue(m._createEvent("adplay"))
        m._addEventToQueue(m._createEvent("adplaying"))
      else 
        ' For CSAI, end the playback range, since CSAI ads have their own playhead
        m._endPlaybackRange(m._playerPlayheadTime)
      end if
    else if eventType = "PodComplete"
      m._addEventToQueue(m._createEvent("adbreakend"))
      m._Flag_FailedAdsErrorSet = false
      m._Flag_rafInAdBreak = false
      ' In the case that this is SSAI, we need to signal a play and playing event
      if m._Flag_useSSAI = true
        willEmitDeferredContentPlaying = m._Flag_deferredContentPlayingAfterAd = true AND m.video_state = "playing"
        m._endAdPlayback()
        if willEmitDeferredContentPlaying <> true
          m._Flag_isPaused = false
          m._triggerPlayEvent()

          m._addEventToQueue(m._createEvent("playing"))
        end if
      else 
        ' for CSAI, we need to restart the playback range
        if m._Flag_isPaused <> false 
          m._startPlaybackRange(m._playerPlayheadTime)
        end if
        m._endAdPlayback()
      end if
    else if eventType = "Impression"
      m._addEventToQueue(m._createEvent("adimpression"))
    else if eventType = "Pause"
      if m._lastAdResumeTime <> Invalid
        m._adWatchTime += m._max(0, now - m._lastAdResumeTime)
        m._lastAdResumeTime = Invalid
      end if
      m._addEventToQueue(m._createEvent("adpause"))
    else if eventType = "Start"
      if m._viewTimeToFirstFrame = Invalid
        if m._viewStartTimestamp <> Invalid AND m._viewStartTimestamp <> 0
          date = m._getDateTime()
          now = 0# + date.AsSeconds() * 1000.0# + date.GetMilliseconds()
          m._viewTimeToFirstFrame = now - m._viewStartTimestamp
        end if
      end if
      ' mark us as having another ad being played
      if m._viewAdPlayedCount <> Invalid
        m._viewAdPlayedCount++
      end if
      if m._viewPrerollPlayedCount <> Invalid
        ' CHECK FOR PREROLL
        m._viewPrerollPlayedCount++
      end if
      m._advertProperties = m._getAdvertProperties(ctx)
      m._adWatchTime = 0
      m._beginAdPlayback()
      m._lastAdResumeTime = now

      m._addEventToQueue(m._createEvent("adplay"))
      m._addEventToQueue(m._createEvent("adplaying"))
    else if eventType = "Resume"
      m._beginAdPlayback()
      m._lastAdResumeTime = now
      m._advertProperties = m._getAdvertProperties(ctx)

      m._addEventToQueue(m._createEvent("adplay"))
      m._addEventToQueue(m._createEvent("adplaying"))
    else if eventType = "Complete"
      if m._lastAdResumeTime <> Invalid
        m._adWatchTime += m._max(0, now - m._lastAdResumeTime)
        m._lastAdResumeTime = Invalid
      end if

      m._totalAdWatchTime += m._adWatchTime
      m._addEventToQueue(m._createEvent("adended"))
      if m._Flag_rafInAdBreak <> true
        m._endAdPlayback()
      end if
    else if eventType = "NoAdsError"
      if m._Flag_FailedAdsErrorSet <> true
        ' For now, aderror events do not support codes and messages, but leaving
        ' this here for now for context in the future
        ' errorCode = ""
        ' errorMessage = ""
        ' if ctx <> Invalid
        '   if ctx.errcode <> Invalid
        '     errorCode = ctx.errcode
        '   end if
        '   if ctx.errmsg <> Invalid
        '     errorMessage = ctx.errmsg
        '   end if
        ' end if
        m._addEventToQueue(m._createEvent("aderror"))
        m._Flag_FailedAdsErrorSet = true
      end if
    else if eventType = "FirstQuartile"
      m._addEventToQueue(m._createEvent("adfirstquartile"))
    else if eventType = "Midpoint"
      m._addEventToQueue(m._createEvent("admidpoint"))
    else if eventType = "ThirdQuartile"
      m._addEventToQueue(m._createEvent("adthirdquartile"))
    else if eventType = "Skip"
      if m._lastAdResumeTime <> Invalid
        m._adWatchTime += m._max(0, now - m._lastAdResumeTime)
        m._lastAdResumeTime = Invalid
      end if
      m._totalAdWatchTime += m._adWatchTime
      m._addEventToQueue(m._createEvent("adskipped"))
      m._addEventToQueue(m._createEvent("adended"))
      if m._Flag_rafInAdBreak <> true
        m._endAdPlayback()
      end if
    end if
  end sub

  prototype._renderStitchedStreamRafEventHandler = sub(eventType, ctx, adMetadata)
    date = m._getDateTime()
    now = 0# + date.AsSeconds() * 1000.0# + date.GetMilliseconds()

    ' If we're handling ad events, we'll need these eventually, so guarantee they're initialized
    if m._adWatchTime = Invalid
      m._adWatchTime = 0
    end if
    if m._totalAdWatchTime = Invalid
      m._totalAdWatchTime = 0
    end if

    if eventType = "AdStateChange"
      state = ctx.state
      m._advertProperties = m._getAdvertProperties(adMetadata)
      if state = "buffering"
        ' the buffering state is the first event we get in a new ad pod, so start
        ' our ad break here if we're not already in one
        if not m._Flag_rssInAdBreak
          m._Flag_rssInAdBreak = true
          m._beginAdPlayback()

          m._addEventToQueue(m._createEvent("adbreakstart"))
        end if

        ' and always trigger adplay
        m._Flag_isPaused = false

        m._addEventToQueue(m._createEvent("adplay"))
      else if state = "playing"
        ' in the playing state, if we are resuming, we need adplay first
        if m._Flag_isPaused
          m._Flag_isPaused = false
          m._addEventToQueue(m._createEvent("adplay"))
        else
          ' starting fresh: reset watch time
          m._adWatchTime = 0
        end if
        ' and always emit adplaying
        m._beginAdPlayback()
        m._lastAdResumeTime = now
        m._addEventToQueue(m._createEvent("adplaying"))
      else if state = "paused"
        if m._lastAdResumeTime <> Invalid
          m._adWatchTime += m._max(0, now - m._lastAdResumeTime)
          m._lastAdResumeTime = Invalid
        end if
        m._Flag_isPaused = true
        m._addEventToQueue(m._createEvent("adpause"))
      end if
    else if eventType = "PodStart"
      ' Need to handle PodStart for non-pre-rolls
      if not m._Flag_rssInAdBreak
        m._Flag_rssInAdBreak = true
        m._beginAdPlayback()
        m._adWatchTime = 0
        m._lastAdResumeTime = now
        if not m._Flag_isPaused
          m._Flag_isPaused = true
          m._addEventToQueue(m._createEvent("pause"))
        end if

        m._addEventToQueue(m._createEvent("adbreakstart"))
      end if
    else if eventType = "Complete"
      ' Complete signals an ad has finished playback
      m._Flag_rssAdEnded = true
      if m._lastAdResumeTime <> Invalid
        m._adWatchTime += m._max(0, now - m._lastAdResumeTime)
        m._lastAdResumeTime = Invalid
      end if

      m._totalAdWatchTime += m._adWatchTime
      m._addEventToQueue(m._createEvent("adended"))
      m._endAdPlayback()
    else if eventType = "Impression"
      ' When an additional ad is played within an ad pod, we do not get
      ' the AdStateChange events or anything other than the Impression
      ' event to know that a new ad was played
      if m._Flag_rssAdEnded
        m._Flag_rssAdEnded = false
        m._adWatchTime = 0
        m._beginAdPlayback()
        m._lastAdResumeTime = now

        m._addEventToQueue(m._createEvent("adplay"))
        m._addEventToQueue(m._createEvent("adplaying"))
      end if
    else if eventType = "PodComplete"
      m._Flag_rssInAdBreak = false
      m._Flag_isPaused = true

      m._addEventToQueue(m._createEvent("adbreakend"))
      m._endAdPlayback()
    else if eventType = "ContentPosition"
      ' we have a special case here to track the start of content after an ad break
      if not m._Flag_rssInAdBreak
        if m._Flag_isPaused
          m._Flag_isPaused = false
          m._triggerPlayEvent()

          m._startPlaybackRange(m._playerPlayheadTime)
          m._addEventToQueue(m._createEvent("playing"))
        end if
      end if
    else if eventType = "ContentStateChange"
      ' We really only care about this if we're _not_ in an ad break
      if not m._Flag_rssInAdBreak
        state = ctx.state
        if state = "buffering"
          m._Flag_suppressNextContentPlayingAfterAd = false
          ' if m._Flag_isPaused
            m._Flag_isPaused = false
            m._triggerPlayEvent()
          ' end if
        else if state = "playing"
          if m._Flag_suppressNextContentPlayingAfterAd = true
            m._Flag_suppressNextContentPlayingAfterAd = false
            return
          end if

          ' We get the playing event after buffering on initial startup, but
          ' also again on unpausing (without the buffering event), so we need
          ' to send play if we're currently paused
          if m._Flag_isPaused
            m._Flag_isPaused = false
            m._triggerPlayEvent()
          end if

          m._startPlaybackRange(m._playerPlayheadTime)
          m._addEventToQueue(m._createEvent("playing"))
        else if state = "paused"
          m._Flag_suppressNextContentPlayingAfterAd = false
          m._Flag_isPaused = true
          m._addEventToQueue(m._createEvent("pause"))
        end if
      end if
    end if
  end sub

  prototype.pollingIntervalHandler = sub(pollingIntervalEvent)
    if m.video = Invalid then return
    if m._Flag_isPaused = true then return

    ' Position is now handled by videoPositionChangeHandler to avoid rendezvous
    ' if m.video.position < m.MAX_VIDEO_POSITION_JUMP
    '   m._playerPlayheadTime = m.video.position
    ' end if

    m._setBufferingMetrics()
    m._updateContentPlaybackTime()

    m._updateTotalWatchTime()
    m._updateLastReportedPositionFlag()
  end sub

  ' ' //////////////////////////////////////////////////////////////
  ' ' INTERNAL METHODS
  ' ' //////////////////////////////////////////////////////////////

  prototype._updateLastReportedPositionFlag = sub()
    if m._playerPlayheadTime = m._Flag_lastReportedPosition then return
    if m._playerPlayheadTime <> Invalid
      m._Flag_lastReportedPosition = m._playerPlayheadTime
    end if
  end sub

  prototype._updateContentPlaybackTime = sub()
    if m._playerPlayheadTime = Invalid then return
    if m._playerPlayheadTime <= m._Flag_lastReportedPosition then return
    if m.video_state <> "playing" then return
    if m._contentPlaybackTime = Invalid then return

    timeDelta = m._playerPlayheadTime - m._Flag_lastReportedPosition

    ' Guard against suspiciously large jumps
    if timeDelta > 100 then return

    m._contentPlaybackTime = m._contentPlaybackTime + (timeDelta * 1000)
  end sub

  prototype._updateTotalWatchTime = sub()
    if m.video_state = "paused" then return
    if m._viewWatchTime = Invalid then return
    if m._viewStartTimestamp = Invalid then return
    if m._viewTimeToFirstFrame = Invalid then return
    if m._viewRebufferDuration = Invalid then return
    if m._contentPlaybackTime = Invalid then return

    m._viewWatchTime = m._viewTimeToFirstFrame + m._viewRebufferDuration + m._contentPlaybackTime
    m._cumulativePlayingTime = m._contentPlaybackTime + m._totalAdWatchTime
  end sub

  prototype._toEpochMs = function(value as Dynamic) as Dynamic
    valueType = Type(value)
    if valueType = "roString" OR valueType = "String"
      value = ParseJson(value.Trim())
      valueType = Type(value)
    end if
    if valueType = "roInt" OR valueType = "roInteger" OR valueType = "Integer" OR valueType = "roLongInteger" OR valueType = "LongInteger" OR valueType = "roFloat" OR valueType = "Float" OR valueType = "roDouble" OR valueType = "Double"
      return 0# + value
    end if
    return Invalid
  end function

  prototype._setBufferingMetrics = sub()
    if m._Flag_RebufferingStarted <> true then return
    if m._viewRebufferDuration = Invalid then return

    m._viewRebufferDuration = m._viewRebufferDuration + (m.pollTimer.duration * 1000)
    if m._viewWatchTime <> Invalid AND m._viewWatchTime > 0
      m._viewRebufferPercentage = m._viewRebufferDuration / m._viewWatchTime
    end if
  end sub

  prototype._addEventToQueue = sub(_event as Object)
    m._logEvent(_event)
    ' If the heartbeat is running restart it.
    if m._Flag_heartbeatTimerRunning
      m.heartbeatTimer.control = "stop"
      m.heartbeatTimer.control = "start"
    end if

    ' Only queue up the event if we have not reached
    ' the max queue size
    if m._eventQueue.count() <= m.MAX_QUEUE_LENGTH
      m._eventQueue.push(_event)
    end if
  end sub

  prototype.isQueueEmpty = function() as Boolean
    return m._eventQueue.count() = 0
  end function

  prototype.LIGHT_THE_BEACONS = sub()
    ' If a request is already in progress, do nothing
    if m._Flag_beaconRequestInProgress then return

    queueSize = m._eventQueue.count()
    if queueSize = 0 then return

    if queueSize >= m.MAX_BEACON_SIZE
      beacon = []
      for i = 0 To m.MAX_BEACON_SIZE - 1  Step 1
        beacon.push(m._eventQueue.shift())
      end for
    else
      beacon = []
      beacon.Append(m._eventQueue)
      m._eventQueue.Clear()
    end if
    m._sendBeacon(beacon)
  end sub

  prototype._sendBeacon = sub(beacon as Object)
    m._beaconCount++
    if m.dryRun = true
      m._logBeacon(beacon, "DRY-BEACON")
    else
      if beacon.count() > 0
        m._logBeacon(beacon, "BEACON")
        ' This is the batch currently governed by the existing backoff retry flow.
        m._beaconInFlight = beacon
        m._minifiedBeacon = []
        for each b in beacon
          m._minifiedBeacon.push(m._minify(b))
        end for
        m._retryCountdown = m.HTTP_RETRIES
        m._Flag_beaconRequestInProgress = true
        m._makeRequest()
      end if
    end if
  end sub

  prototype._makeRequest = sub()
    m._beaconRetryDelay = Invalid
    m._beaconAttemptTimespan = Invalid
    m.connection.AsyncCancel()
    m.connection.SetUrl(m.beaconUrl)
    m.requestId = m.connection.GetIdentity()
    requestBody = {}
    requestBody.events = m._minifiedBeacon
    fBody = FormatJson(requestBody)
    m.connection.AsyncPostFromString(fBody)
  end sub

  prototype._handleHttpEvent = sub(event as Object)
    if not m._Flag_beaconRequestInProgress
      Print "[mux-analytics] HTTP port event received when no request in progress"
      return
    end if

    if type(event) <> "roUrlEvent"
      Print "[mux-analytics] Unknown HTTP port event"
      return 
    end if

    ' Successful exit if a 2xx is returned
    statusCode = event.GetResponseCode()
    if statusCode >= 200 and statusCode < 300
      m._beaconInFlight = Invalid
      m._Flag_beaconRequestInProgress = false
      return
    end if

    ' Otherwise clean it up and set our delay and timer if we're not done
    if m._retryCountdown <= 0
      Print "[mux-analytics] Retries exceeded for beacon, giving up"
      ' Preserve the exhausted batch so the next normal beacon send attempt includes it.
      m._requeueFailedBeacon()
      m._beaconInFlight = Invalid
      m._Flag_beaconRequestInProgress = false
      return
    end if

    base = m._min(m.HEARTBEAT_INTERVAL, 2^(m.HTTP_RETRIES - m._retryCountdown) * 1000)
    m._beaconRetryDelay = Fix(base / 2 + Rnd(0) * base / 2)
    m._beaconAttemptTimespan = CreateObject("roTimespan")
    m._retryCountdown = m._retryCountdown - 1
  end sub

  prototype._retryBeacon = sub()
    ' If we have a retry, do it when ready
    if m._beaconRetryDelay = Invalid or m._beaconAttemptTimespan = Invalid then return

    if m._beaconAttemptTimespan.TotalMilliseconds() >= m._beaconRetryDelay
      m._makeRequest()
    end if
  end sub

  prototype._requeueFailedBeacon = sub()
    if m._beaconInFlight = Invalid OR m._beaconInFlight.count() = 0 then return
    ' Requeue ahead of newer events to preserve ordering as much as possible.
    requeued = []
    requeued.Append(m._beaconInFlight)
    requeued.Append(m._eventQueue)
    while requeued.count() > m.MAX_QUEUE_LENGTH
      requeued.Pop()
    end while
    m._eventQueue = requeued
  end sub

  prototype._startView = sub(setByClient = false as Boolean)
    if setByClient = true
      m._clientOperatedStartAndEnd = true
    end if
    if m._clientOperatedStartAndEnd = true AND setByClient = false then return
    if m._inView = false
      m._resetAdPlaybackState()
      m.heartbeatTimer.control = "start"
      m._Flag_heartbeatTimerRunning = true
      m.pollTimer.control = "start"
      m._viewSequence = 0
      if m._playerViewCount <> Invalid
        m._playerViewCount++
      end if
      m._viewId = m._generateGUID()
      m._viewWatchTime = 0
      m._adWatchTime = 0
      m._totalAdWatchTime = 0
      m._cumulativePlayingTime = 0
      m._contentPlaybackTime = 0
      m._viewRebufferCount = 0
      m._viewRebufferDuration = 0
      m._viewSeekCount = 0
      m._viewSeekDuration = 0#
      m._viewAdPlayedCount = 0
      m._viewPrerollPlayedCount = 0

      m._lastSourceWidth = 0
      m._lastSourceHeight = 0
      m._totalBytes = 0
      m._totalLoadTime = 0
      m._segmentRequestCount = 0
      m._segmentRequestFailedCount = 0
      m._viewApiEncryptionRequestCount = 0
      m._requestCompletedCount = 0
      m._totalLatency = 0

      m._playbackRanges = []
      m._currentPlaybackRangeStart = Invalid
      
      m._Flag_lastReportedPosition = 0
      m._Flag_atLeastOnePlayEventForContent = false
      m._Flag_isSeeking = false
      m._Flag_RebufferingStarted = false
      m._Flag_seekRequested = false
      date = m._getDateTime()
      m._viewStartTimestamp = 0# + date.AsSeconds() * 1000.0#  + date.GetMilliseconds()

      if m.video <> Invalid
        if m.video.content <> Invalid
          if m.video.contentIsPlaylist
            m._videoContentProperties = m._getVideoContentProperties(m.video.content.getChild(m.video.contentIndex))
          else
            m._videoContentProperties = m._getVideoContentProperties(m.video.content)
          end if
        end if
        m._videoProperties = m._getVideoProperties(m.video)
      end if

      ' Send playbackmodechange event
      props = {}
      props.player_playback_mode = "standard"
      props.view_playing_time_ms_cumulative = m._cumulativePlayingTime
      props.ad_playing_time_ms_cumulative = m._totalAdWatchTime
      m._addEventToQueue(m._createEvent("playbackmodechange", props))

      ' Fire initial networkchange event
      initialConnectionType = _getEffectiveConnectionType(m.deviceInfo)
      m._lastConnectionType = initialConnectionType
      m._fireNetworkChangeEvent(initialConnectionType)

      ' fire an initial change event if ready
      m._checkTextTrackState()
      m._checkAudioTrackState()

      m._addEventToQueue(m._createEvent("viewstart"))

      m._inView = true
    end if
  end sub

  prototype._endView = sub(setByClient = false as Boolean)
    if m._clientOperatedStartAndEnd = true AND setByClient = false then return
    if m._clientOperatedStartAndEnd = false AND setByClient = true then return
    if m._inView = true
      m.heartbeatTimer.control = "stop"
      m._Flag_heartbeatTimerRunning = false
      m.pollTimer.control = "stop"

      m._endPlaybackRange(m._playerPlayheadTime)
      m._addEventToQueue(m._createEvent("viewend"))
      m._resetAdPlaybackState()
      m._inView = false
      m._viewId = Invalid
      m._viewStartTimestamp = Invalid
      m._viewSequence = Invalid
      m._playerPlayheadTime = Invalid
      m._viewTimeToFirstFrame = Invalid
      m._playerTimeToFirstFrame = Invalid
      m._contentPlaybackTime = Invalid
      m._viewWatchTime = Invalid
      m._adWatchTime = Invalid
      m._lastAdResumeTime = Invalid
      m._totalAdWatchTime = Invalid
      m._cumulativePlayingTime = Invalid
      m._viewRebufferCount = Invalid
      m._viewRebufferDuration = Invalid
      m._viewRebufferFrequency! = Invalid
      m._viewRebufferPercentage = Invalid
      m._viewSeekCount = Invalid
      m._viewSeekDuration = Invalid
      m._viewAdPlayedCount = Invalid
      m._viewPrerollPlayedCount = Invalid
      m._videoSourceFormat = Invalid
      m._videoSourceDuration = Invalid
      m._videoCurrentCdn = Invalid
      m.drmType = Invalid
      m.droppedFrames = Invalid

      m._lastSourceWidth = Invalid
      m._lastSourceHeight = Invalid
      m._lastPlayheadPosition = Invalid
      m._lastVideoSegmentBitrate = Invalid
      m._viewMaxUpscalePercentage = Invalid
      m._viewMaxDownscalePercentage = Invalid
      m._viewTotalUpscaling = Invalid
      m._viewTotalDownscaling = Invalid
      m._viewTotalContentPlaybackTime = Invalid
      m._totalBytes = Invalid
      m._totalLoadTime = Invalid
      m._segmentRequestCount = Invalid
      m._viewMinRequestThroughput = Invalid
      m._viewAverageRequestThroughput = Invalid
      m._viewRequestCount = Invalid
      m._segmentRequestFailedCount = Invalid
      m._lastConnectionType = Invalid
      m._viewApiEncryptionRequestCount = Invalid
      m._requestCompletedCount = Invalid
      m._totalLatency = Invalid
      m._viewMaxRequestLatency = Invalid
      m._viewAverageRequestLatency = Invalid

      ' Text Track Changes
      m._textTrackChangesState = Invalid

      ' Audio Track Changes
      m._audioTrackChangesState = Invalid
    end if
  end sub

  prototype._createEvent = function(eventType as String, eventProperties = {} as Object) as Object
    newEvent = {}

    if m._playerSequence <> Invalid
      m._playerSequence++
    end if

    if m._viewSequence <> Invalid
      m._viewSequence++
    end if

    ' session properties are set once per player session
    if m._sessionProperties <> Invalid
      newEvent.Append(m._sessionProperties)
    end if

    ' video content properties are checked once per view
    if m._videoContentProperties <> Invalid
      newEvent.Append(m._videoContentProperties)
    end if

    'actual video values overwrite video content values such as duration
    if m._videoProperties <> Invalid
      newEvent.Append(m._videoProperties)
    end if

    'advert properties are checked during ad events
    if m._advertProperties <> Invalid
      newEvent.Append(m._advertProperties)
    end if

    'dynamic properties are checked during every event
    dynamicProperties = m._getDynamicProperties()
    newEvent.Append(dynamicProperties)
    newEvent.Append(eventProperties)

    'customer can overwrite ALL properties should they wish'
    if m._configProperties <> Invalid
      newEvent.Append(m._configProperties)
    end if
    ' Warn if env_key is not set
    if newEvent.env_key = Invalid OR newEvent.env_key = ""
      if m._playerSequence <> Invalid AND m._playerSequence < 2
        Print "[mux-analytics] warning env_key not set."
      end if
    end if

    date = m._getDateTime()
    newEvent.viewer_time = FormatJson(0# + date.AsSeconds() * 1000.0#  + date.GetMilliseconds())

    newEvent.event = eventType
    return newEvent
  end function

  ' called once per application session'
  prototype._getSessionProperties = function() as Object
    props = {}
    deviceInfo = m._getDeviceInfo()
    appInfo = m._getAppInfo()
    firmwareVersion = _firmwareVersionNumber(deviceInfo)

    ' HARDCODED
    props.player_sequence_number = 1
    props.player_software_name = m.PLAYER_SOFTWARE_NAME
    props.player_software_version = firmwareVersion
    props.viewer_application_name = appInfo.GetTitle() ' let them override
    props.viewer_application_version = appInfo.GetVersion()
    props.viewer_device_name = deviceInfo.GetModelDisplayName()
    props.viewer_device_category = "tv"
    props.viewer_device_manufacturer = deviceInfo.GetModelDetails()["VendorName"]
    ' If GetModel() is invalid, try the specific model number
    seriesModel = deviceInfo.GetModel()
    if seriesModel = Invalid
      seriesModel = deviceInfo.GetModelDetails()["ModelNumber"]
    end if
    props.viewer_device_model = seriesModel
    props.viewer_os_family = "Roku OS"
    props.viewer_os_version = firmwareVersion
    connectionType = _getConnectionType(deviceInfo)
    if connectionType <> Invalid
      props.viewer_connection_type = connectionType
    end if
    props.mux_api_version = m.MUX_API_VERSION
    props.player_mux_plugin_name = m.MUX_SDK_NAME
    props.player_mux_plugin_version = m.MUX_SDK_VERSION
    props.player_language_code = deviceInfo.GetCurrentLocale()
    videoMode = deviceInfo.GetVideoMode()
    props.player_width = m._getVideoPlaybackMetric(videoMode, "width")
    props.player_height = m._getVideoPlaybackMetric(videoMode, "height")
    props.player_is_fullscreen = m.PLAYER_IS_FULLSCREEN
    props.beacon_domain = m._getDomain(m.beaconUrl)

    ' We are moving towards using GUID style instance IDs
    props.player_instance_id = m._generateGUID()
    ' DEVICE INFO
    if m._Flag_useRandomMuxViewerId
      props.mux_viewer_id = m._generateGUID()
    else
      props.mux_viewer_id = deviceInfo.GetRIDA()
    end if
    return props
  end function

  ' called once per video'
  prototype._getVideoProperties = function(video as Object) as Object
    props = {}
    if video <> Invalid
      if video.duration <> Invalid AND video.duration > 0
        m._videoSourceDuration = video.duration * 1000
      end if

      if video.videoFormat <> Invalid AND video.videoFormat <> ""
        m._videoSourceFormat = video.videoFormat
      end if

      if video.audioFormat <> Invalid AND video.audioFormat <> ""
        m._audioSourceFormat = video.audioFormat
      end if
    end if

    return props
  end function

  ' Set called per video content'
  prototype._getVideoContentProperties = function(incomingContent as Object) as Object
    props = {}
    if incomingContent <> Invalid
      content = incomingContent.GetFields()
      if content.title <> Invalid AND (type(content.title) = "String" OR type(content.title) = "roString") AND content.title <> ""
        props.video_title = content.title
      end if
      if content.TitleSeason <> Invalid AND (type(content.TitleSeason) = "String" OR type(content.TitleSeason) = "roString") AND content.TitleSeason <> ""
        props.video_series = content.TitleSeason
      end if
      if content.Director <> Invalid AND (type(content.Director) = "String" OR type(content.Director) = "roString") AND content.Director <> ""
        props.video_producer = content.Director
      end if
      if content.video_id <> Invalid AND (type(content.video_id) = "String" OR type(content.video_id) = "roString") AND content.video_id <> ""
        props.video_id = content.video_id
      end if
      if content.ContentType <> Invalid
        if type(content.ContentType) = "roInt"
          if content.ContentType = 1
            props.video_content_type = "movie"
          else if content.ContentType = 2
            props.video_content_type = "series"
          else if content.ContentType = 3
            props.video_content_type = "season"
          else if content.ContentType = 4
            props.video_content_type = "episode"
          else if content.ContentType = 5
            props.video_content_type = "audio"
          end if
        else
          props.video_content_type = content.ContentType
        end if
      end if

      if content.URL <> Invalid and content.URL <> ""
        props.video_source_url = content.URL
        props.video_source_hostname = m._getHostname(content.URL)
        props.video_source_domain = m._getDomain(content.URL)
        if m._videoSourceFormat = Invalid OR m._videoSourceFormat = ""
          m._videoSourceFormat = m._getVideoFormat(content.URL)
        end if
      end if

      if content.StreamFormat <> Invalid AND (type(content.StreamFormat) = "String" OR type(content.StreamFormat) = "roString") AND content.StreamFormat <> "(null)"
        props.video_source_mime_type = m._convertStreamFormat(content.StreamFormat)
      end if

      if content.Live <> Invalid
        if content.Live = true
          props.video_source_is_live = "true"
        else
          props.video_source_is_live = "false"
        end if
      end if
      if content.Length <> Invalid AND content.Length > 0
        m._videoSourceDuration = content.Length * 1000
      end if
    end if

    return props
  end function

  ' called once per advert session'
  prototype._getAdvertProperties = function(adData as Object) as Object
    props = {}
    if adData <> Invalid
      ad = adData.ad
      adIndex = adData.adIndex
      adTagUrl = adData.adTagUrl
      if ad <> Invalid
        if adIndex <> Invalid AND adIndex = 1 'preroll only'
          if ad.streams <> Invalid
            if ad.streams.count() > 0
              if ad.streams[0].url <> Invalid
                adUrl = ad.streams[0].url
                if adUrl <> Invalid AND adUrl <> ""
                  props.view_preroll_ad_asset_hostname = m._getHostname(adUrl)
                  props.view_preroll_ad_asset_domain = m._getDomain(adUrl)
                end if
              end if
            end if
          end if
        end if
      end if
      if adTagUrl <> Invalid AND adTagUrl <> ""
        props.view_preroll_ad_tag_hostname = m._getHostname(adTagUrl)
        props.view_preroll_ad_tag_domain = m._getDomain(adTagUrl)
      end if
      if adData.mux <> Invalid
        if adData.mux.ad_type <> Invalid
          props.ad_type = adData.mux.ad_type
        end if
      end if
    end if
    return props
  end function

  ' called once per event
  ' Note - when a number that _should_ be an integer is copied over,
  ' we force it into that format to help FormatJson do its job correctly
  ' later. Also, timestamps need to be `FormatJson`d immediately to
  ' try to make sure those don't get into scientific notation
  prototype._getDynamicProperties = function() as Object
    props = {}
    if m.video <> Invalid
      if m._Flag_isPaused = true
        props.player_is_paused = "true"
      else
        props.player_is_paused = "false"
      end if
      if m._playerTimeToFirstFrame = Invalid AND m.video.timeToStartStreaming <> Invalid AND m.video.timeToStartStreaming <> 0
        m._playerTimeToFirstFrame = Int(m.video.timeToStartStreaming * 1000)
        props.player_time_to_first_frame = m._playerTimeToFirstFrame
      end if
      if m._playerPlayheadTime <> Invalid
        props.player_playhead_time = Int(m._playerPlayheadTime * 1000)
      end if
    end if
    if m.drmType <> Invalid 
      props.view_drm_type = m.drmType
    end if
    if m.droppedFrames <> Invalid
      props.view_dropped_frames_count = m.droppedFrames
    end if
    if m._playerSequence <> Invalid AND m._playerSequence <> 0
      props.player_sequence_number = Int(m._playerSequence)
    end if
    if m._playerViewCount <> Invalid AND m._playerViewCount <> 0
      props.player_view_count = Int(m._playerViewCount)
    end if
    if m._viewSequence <> Invalid AND m._viewSequence <> 0
      props.view_sequence_number = Int(m._viewSequence)
    end if
    if m._viewID <> Invalid AND m._viewID <> ""
      props.view_id = m._viewID
    end if
    if m._startTimestamp <> Invalid AND m._startTimestamp <> 0
      props.player_start = FormatJson(m._startTimestamp)
    end if
    if m._viewStartTimestamp <> Invalid AND m._viewStartTimestamp <> 0
      props.view_start = FormatJson(m._viewStartTimestamp)
    end if
    if m._viewTimeToFirstFrame <> Invalid AND m._viewTimeToFirstFrame <> 0
      props.view_time_to_first_frame = Int(m._viewTimeToFirstFrame)
    end if
    if m._contentPlaybackTime <> Invalid AND m._contentPlaybackTime <> 0
      props.view_content_playback_time = Int(m._contentPlaybackTime)
      props.view_total_content_playback_time = Int(m._contentPlaybackTime)
    end if
    if m._viewWatchTime <> Invalid AND m._viewWatchTime <> 0
      props.view_watch_time = Int(m._viewWatchTime)
    end if
    if m._viewRebufferCount <> Invalid AND m._viewRebufferCount > 0
      props.view_rebuffer_count = Int(m._viewRebufferCount)
      if m._viewRebufferDuration <> Invalid
        props.view_rebuffer_duration = Int(m._viewRebufferDuration)
      end if
      if m._viewRebufferPercentage <> Invalid
        props.view_rebuffer_percentage = m._viewRebufferPercentage
      end if
      if m._viewRebufferFrequency! <> Invalid
        props.view_rebuffer_frequency = m._viewRebufferFrequency!
      end if
    end if
    if m._viewSeekCount <> Invalid
      props.view_seek_count = Int(m._viewSeekCount)
    end if
    if m._viewSeekDuration <> Invalid
      props.view_seek_duration = Int(m._viewSeekDuration)
    end if
    if m._viewAdPlayedCount <> Invalid
      props.view_ad_played_count = Int(m._viewAdPlayedCount)
    end if
    if m._viewPrerollPlayedCount <> Invalid AND m._viewPrerollPlayedCount > 0
      props.view_preroll_played = "true"
    else
      props.view_preroll_played = "false"
    end if
    if m._videoSourceFormat <> Invalid
      props.video_source_format = m._videoSourceFormat
    end if
    if m._videoSourceDuration <> Invalid
      props.video_source_duration = Int(m._videoSourceDuration)
    end if
    if m._viewMaxUpscalePercentage <> Invalid
      props.view_max_upscale_percentage = m._viewMaxUpscalePercentage
    end if
    if m._viewMaxDownscalePercentage <> Invalid
      props.view_max_downscale_percentage = m._viewMaxDownscalePercentage
    end if
    if m._viewTotalContentPlaybackTime <> Invalid
      props.view_total_content_playback_time = m._viewTotalContentPlaybackTime
    end if
    if m._viewTotalUpscaling <> Invalid
      props.view_total_upscaling = m._viewTotalUpscaling
    end if
    if m._viewTotalDownscaling <> Invalid
      props.view_total_downscaling = m._viewTotalDownscaling
    end if
    if m._viewMinRequestThroughput <> Invalid
      props.view_min_request_throughput = FormatJson(m._viewMinRequestThroughput)
    end if
    if m._viewAverageRequestThroughput <> Invalid
      props.view_average_request_throughput = FormatJson(m._viewAverageRequestThroughput)
    end if
    if m._viewRequestCount <> Invalid
      props.view_request_count = m._viewRequestCount
    end if
    if m._viewMaxRequestLatency <> Invalid
      props.view_max_request_latency = Int(m._viewMaxRequestLatency)
    end if
    if m._viewAverageRequestLatency <> Invalid
      props.view_average_request_latency = Int(m._viewAverageRequestLatency)
    end if
    if m._cumulativePlayingTime <> Invalid AND m._cumulativePlayingTime > 0
      props.view_playing_time_ms_cumulative = m._cumulativePlayingTime
    end if
    if m._totalAdWatchTime <> Invalid AND m._totalAdWatchTime > 0
      props.ad_playing_time_ms_cumulative = m._totalAdWatchTime
    end if
    if m._playbackRanges <> Invalid AND m._playbackRanges.count() > 0
      props.video_playback_range = m._stringifiedPlaybackRanges(m._playbackRanges)
    end if
    if m._configProperties <> Invalid AND m._configProperties.player_init_time <> Invalid
      playerInitTime = m._toEpochMs(m._configProperties.player_init_time)

      if playerInitTime <> Invalid
        if playerInitTime > 0
          props.player_startup_time = Int(m._startTimestamp - playerInitTime)
          if m._viewTimeToFirstFrame <> Invalid AND m._viewTimeToFirstFrame <> 0
            props.view_aggregate_startup_time = Int(m._viewTimeToFirstFrame + (m._startTimestamp - playerInitTime))
          end if
        end if
      end if
    end if

    return props
  end function

  prototype._getDomain = function(url as String) as String
    domain = ""
    strippedUrl = url.Split("//")
    if strippedUrl.count() = 1
      url = strippedUrl[0]
    else if strippedUrl.count() > 1
      if strippedUrl[0].len() > 7
        url = strippedUrl[0]
      else
        url = strippedUrl[1]
      end if
    end if
    splitRegex = CreateObject("roRegex", "[\/|\?|\#]", "")
    strippedUrl = splitRegex.Split(url)
    if strippedUrl.count() > 0
      url = strippedUrl[0]
    end if
    domainRegex = CreateObject("roRegex", "([a-z0-9\-]+)\.([a-z0-9\-]+|[a-z0-9\-]{2}\.[a-z0-9\-]+)$", "i")
    matchResults = domainRegex.Match(url)
    if matchResults.count() > 0
      domain = matchResults[0]
    end if
    return domain
  end function

  prototype._getHostname = function(url as String) as String
    host = ""
    hostRegex = CreateObject("roRegex", "([a-z0-9\-]+)(\.)([a-z0-9\-\.]+)", "i")
    matchResults = hostRegex.Match(url)
    if matchResults.count() > 0
      host = matchResults[0]
    end if
    return host
  end function

  prototype._getHostnameAndPath= function(src as String) as String
    hostAndPath = src
    hostAndPathRegEx = CreateObject("roRegex", "^https?://", "")
    parts = hostAndPathRegEx.split(src)
    if parts <> Invalid AND parts.count() > 0
      if parts.count() > 1
        parts.shift()
      end if
      if parts.count() > 1
        hostAndPath = parts.join()
      else
        hostAndPath = parts[0]
      end if
      hostAndPathRegEx = CreateObject("roRegex", "\?|#", "")
      parts = hostAndPathRegEx.split(hostAndPath)
      if parts.count() > 1
        hostAndPath = parts[0]
      end if
    end if
    return hostAndPath
  end function

  prototype._convertStreamFormat = function(format as String) as String
    if format = "mp4"
      return "video/mp4"
    else if format = "wma"
      return "video/x-ms-wma"
    else if format = "mp3"
      return "audio/mpeg"
    else if format = "hls"
      return "application/x-mpegurl"
    else if format = "ism"
      return "application/vnd.ms-sstr+xml"
    else if format = "dash"
      return "application/dash+xml"
    else if format = "mkv"
      return "video/x-matroska"
    else if format = "mka"
      return "audio/x-matroska"
    else if format = "mks"
      return "video/x-matroska"
    else if format = "wmv"
      return "video/x-ms-wmv"
    else
      return format
    end if
  end function

  prototype._getVideoFormat = function(url as String) as String
    formatRegex = CreateObject("roRegex", "\*?\.([^\.]*?)(\?|\/$|$|#).*", "i")
    if formatRegex <> Invalid
      extension = formatRegex.Match(url)
      if extension <> Invalid AND extension.count() > 1
        return extension[1]
      end if
    end if

    return "unknown"
  end function

  ' return format: Array of strings in the format "startTime:endTime" in milliseconds
  prototype._stringifiedPlaybackRanges = function(ranges as Object) as Object
    if ranges = Invalid OR ranges.count() = 0
      return Invalid
    end if

    ' Expects an array of objects with start and end properties
    result = []
    for each range in ranges
      if range.start <> Invalid AND range.end <> Invalid
        startMs = m._floatSecsToMillis(range.start)
        endMs = m._floatSecsToMillis(range.end)
        rangeStr = startMs.ToStr() + ":" + endMs.ToStr()
        result.push(rangeStr)
      end if
    end for
    return result
  end function

  prototype._startPlaybackRange = sub(startPlayheadTimeSec)
    if startPlayheadTimeSec = Invalid 
      print "[mux-analytics] Warning: Attempted to start playback range with invalid start time"
      return
    end if

    ' only start a new playback range if one is not already open.
    if m._currentPlaybackRangeStart = Invalid
      m._currentPlaybackRangeStart = startPlayheadTimeSec
    else 
      print "[mux-analytics] ignoring startPlaybackRange at " + Str(startPlayheadTimeSec) + ". range already open at " + Str(m._currentPlaybackRangeStart)
    end if
  end sub

  prototype._endPlaybackRange = sub(endingPlayheadTimeSec)
    if m._currentPlaybackRangeStart <> Invalid AND endingPlayheadTimeSec <> Invalid
      range = m._createPlaybackRange(m._currentPlaybackRangeStart, endingPlayheadTimeSec)
      if range <> Invalid
        m._playbackRanges.push(range)
      end if

      m._currentPlaybackRangeStart = Invalid
    else 
      print "[mux-analytics] Warning: Attempted to end playback range with invalid start or end time"
    end if
  end sub

  prototype._createPlaybackRange = function(startSec as Float, endSec as Float) as Object
    if startSec = Invalid OR endSec = Invalid OR startSec >= endSec
      print "Invalid start or end time for playback range"
      return Invalid
    end if

    range = {
      start: startSec,
      end: endSec
    }

    return range
  end function

  prototype._setCookieData = sub(data as Object)
    cookie = _createRegistry()
    cookie.Write("UserRegistrationToken", data)
    cookie.Flush()
  end sub

  prototype._getCookieData = function() as dynamic
    cookie = _createRegistry()
    if cookie.Exists("UserRegistrationToken")
      return cookie.Read("UserRegistrationToken")
    end if
    return Invalid
  end function

  prototype._minify = function(src as Object) as Object
    result = {}

    for each key in src
      if key = "_"
        result["__"] = src[key]
      else 
        keyParts = key.split("_")
        newKey = ""
        s = keyParts.count()

        if s > 0
          firstPart = keyParts[0]
          if m._firstWords[firstPart] <> Invalid
            newKey = m._firstWords[firstPart]
          else if firstPart <> ""
            newKey = "_" + firstPart + "_"
          end if
        end if

        for i = 1 To s - 1  Step 1
          nextPart = keyParts[i]

          if nextPart <> ""
            if m._subsequentWords[nextPart] <> Invalid
              newKey = newKey + m._subsequentWords[nextPart]
            else if nextPart.len() > 0 AND nextPart.toInt() > 0 AND nextPart.toInt() = Int(nextPart.toInt())
              ' Make sure the value is an integer, not decimal
              newKey = newKey + nextPart
            else
              newKey = newKey + "_" + nextPart + "_"
            end if
          endif
        end for

        result[newKey] = src[key]
      endif
    end for

    return result
  end function

  prototype._createBeaconUrl = function (key as String, domain = "litix.io" as String) as String
    if m.manifestBaseUrl <> Invalid AND m.manifestBaseUrl <> ""
      return m.manifestBaseUrl
    end if
    keyRegex = CreateObject("roRegex", "^[a-z0-9]+$", "i")
    result = "https://"
    subdomain = "img"
    if keyRegex <> Invalid
      keyValid = keyRegex.isMatch(key)
      if keyValid = true
        subdomain = key
      end if
    end if
    result = result + subdomain
    result = result + "." + domain

    return result
  end function

  prototype._generateShortID = function () as String
    randomNumber = Rnd(0)*2176782336
    randomNumber = randomNumber << 2
    shortID = Right(StrI(randomNumber, 36), 6)
    return shortID
  end function

  prototype._getVideoPlaybackMetric = function (videoMode as String, metricType as String) as String
    result = ""
    metrics = {
      "480i":     {width: "720", height: "480", aspect: "4:3", refresh: "60 Hz", depth: "8 Bit"},
      "480p":    {width: "720", height: "480", aspect: "4:3", refresh: "60 Hz", depth: "8 Bit"},
      "576i25":  {width: "720", height: "576", aspect: "4:3", refresh: "25 Hz", depth: "8 Bit"},
      "576p50":  {width: "720", height: "576", aspect: "4:3", refresh: "50 Hz", depth: "8 Bit"},
      "576p60":  {width: "720", height: "576", aspect: "4:3", refresh: "60 Hz", depth: "8 Bit"},
      "720p50":  {width: "1280", height: "720 ", aspect: "16:9", refresh: "50 Hz", depth: "8 Bit"},
      "720p":    {width: "1280", height: "720 ", aspect: "16:9", refresh: "60 Hz", depth: "8 Bit"},
      "1080i50": {width: "1920", height: "1080", aspect: "16:9", refresh: "50 Hz", depth: "8 Bit"},
      "1080i":   {width: "1920", height: "1080", aspect: "16:9", refresh: "60 Hz", depth: "8 Bit"},
      "1080p24": {width: "1920", height: "1080", aspect: "16:9", refresh: "24 Hz", depth: "8 Bit"},
      "1080p25": {width: "1920", height: "1080", aspect: "16:9", refresh: "25 Hz", depth: "8 Bit"},
      "1080p30": {width: "1920", height: "1080", aspect: "16:9", refresh: "30 Hz", depth: "8 Bit"},
      "1080p50": {width: "1920", height: "1080", aspect: "16:9", refresh: "50 Hz", depth: "8 Bit"},
      "1080p":   {width: "1920", height: "1080", aspect: "16:9", refresh: "60 Hz", depth: "8 Bit"},
      "2160p25": {width: "3840", height: "2160", aspect: "16:9", refresh: "25 Hz", depth: "8 Bit"},
      "2160p24": {width: "3840", height: "2160", aspect: "16:9", refresh: "24 Hz", depth: "8 Bit"},
      "2160p30": {width: "3840", height: "2160", aspect: "16:9", refresh: "30 Hz", depth: "8 Bit"},
      "2160p50": {width: "3840", height: "2160", aspect: "16:9", refresh: "50 Hz", depth: "8 Bit"},
      "2160p60": {width: "3840", height: "2160", aspect: "16:9", refresh: "60 Hz", depth: "8 Bit"},
      "2160p24b10": {width: "3840", height: "2160", aspect: "16:9", refresh: "24 Hz", depth: "10 Bit"},
      "2160p25b10": {width: "3840", height: "2160", aspect: "16:9", refresh: "25 Hz", depth: "10 Bit"},
      "2160p50b10": {width: "3840", height: "2160", aspect: "16:9", refresh: "50 Hz", depth: "10 Bit"},
      "2160p30b10": {width: "3840", height: "2160", aspect: "16:9", refresh: "30 Hz", depth: "10 Bit"},
      "2160p60b10": {width: "3840", height: "2160", aspect: "16:9", refresh: "60 Hz", depth: "10 Bit"},
      "4320p60": { width: "7680", height: "4320", aspect: "16:9", refresh: "60 Hz", depth: "12 Bit"},
      "4320p60b10": { width: "7680", height: "4320", aspect: "16:9", refresh: "60 Hz", depth: "12 Bit"}
    }
    if metrics[videoMode] <> Invalid
      modeMetrics = metrics[videoMode]
      if modeMetrics[metricType] <> Invalid
        result = modeMetrics[metricType]
      end if
    end if
    return result
  end function

  prototype._generateGUID = function () as String
    pattern = "xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx"
    randomizeX = function() as String
      return StrI(Rnd(0) * 16, 16)
    end function
    randomizeY = function() as String
      randomNumber = Rnd(0) * 16
      randomNumber = randomNumber + 3
      if randomNumber >= 16
        randomNumber = 8
      end if
      return StrI(randomNumber, 16)
    end function
    patternArray = pattern.split("")
    viewId = ""
    for each char in patternArray
      if char = "x"
        viewId = viewId + randomizeX()
      else if char = "y"
        viewId = viewId + randomizeY()
      else
        viewId = viewId + char
      end if
    end for
    return viewId
  end function

  prototype._logBeacon = sub(eventArray as Object, title = "BEACON" as String)
    if m.debugBeacons <> "full" AND m.debugBeacons <> "partial" then return
    fullEvent = (m.debugBeacons = "full")
    tot = m.loggingPrefix + title + " (" + eventArray.count().toStr() + ") [ "
    for each evt in eventArray
      if fullEvent = false
        if evt <> Invalid
          tot = tot + " " + evt.event
        end if
      else
        tot = tot + "{"
        for each prop in evt
          tot = tot + prop + ":" + m._safeDebugStr(evt[prop]) + ", "
        end for
        tot = Left(tot, len(tot) - 2)
        tot = tot + "} "
      end if
    end for
    tot = tot + " ]"
    Print tot
  end sub

  prototype._logEvent = sub(event = {} as Object, subtype = "" as String, title = "EVENT" as String)
    if m.debugEvents = "none" then return
    tot = m.loggingPrefix + title + " " + event.event
    if m.debugEvents = "full"
      tot = tot + "{"
      for each prop in event
        if event[prop] <> Invalid
          tot = tot + prop + ":" + m._safeDebugStr(event[prop]) + ", "
        end if
      end for
      tot = Left(tot, len(tot) - 2)
      tot = tot + "} "
    end if
    Print tot
  end sub

  prototype._getDeviceInfo = function() as Object
    return _createDeviceInfo()
  end function

  prototype._getAppInfo = function() as Object
    return _createAppInfo()
  end function

  prototype._getDateTime = function() as Object
    return CreateObject("roDateTime")
  end function

  prototype._firstWords = {
    "property": "a",
    "env": "a", ' account
    "beacon": "b",
    "custom": "c",
    "ad": "d",
    "event": "e",
    "experiment": "f", ' nothing better to use...
    "internal": "i",
    "mux": "m",
    "response": "n",
    "player": "p",
    "request": "q",
    "retry": "r", ' placeholder for beacons adding retry counts
    "session": "s",
    "timestamp": "t",
    "viewer": "u", ' user
    "video": "v",
    "page": "w", ' web page
    "view": "x",
    "sub": "y" ' cause nowhere else to fit it
  }

  prototype._subsequentWords = {
    "ad": "ad",
    "affiliate": "af",
    "aggregate": "ag",
    "api": "ap",
    "application": "al",
    "audio": "ao",
    "architecture": "ar",
    "asset": "as",
    "autoplay": "au",
    "average": "av",
    "bitrate": "bi",
    "brand": "bn",
    "break": "br",
    "browser": "bw",
    "bytes": "by",
    "business": "bz",
    "cached": "ca",
    "cancel": "cb",
    "codec": "cc",
    "code": "cd",
    "category": "cg",
    "changed": "ch",
    "client": "ci",
    "clicked": "ck",
    "canceled": "cl",
    "config": "cn",
    "count": "co",
    "counter": "ce",
    "complete": "cp",
    "creator": "cq",
    "creative": "cr",
    "captions": "cs",
    "content": "ct",
    "current": "cu",
    "connection": "cx",
    "context": "cz",
    "cumulative": "cv",
    "downscaling": "dg",
    "domain": "dm",
    "cdn": "dn",
    "downscale": "do",
    "drm": "dr",
    "dropped": "dp",
    "duration": "du",
    "device": "dv",
    "dynamic": "dy",
    "enabled": "eb",
    "encoding": "ec",
    "edge": "ed",
    "end": "en",
    "engine": "eg",
    "embed": "em",
    "error": "er",
    "experiments": "ep",
    "errorcode": "es",
    "errortext": "et",
    "event": "ee",
    "events": "ev",
    "expires": "ex",
    "exception": "ez",
    "failed": "fa",
    "first": "fi",
    "family": "fm",
    "format": "ft",
    "fps": "fp",
    "frequency": "fq",
    "frame": "fr",
    "fullscreen": "fs",
    "has": "ha",
    "holdback": "hb",
    "headers": "he",
    "host": "ho",
    "hostname": "hn",
    "height": "ht",
    "id": "id",
    "init": "ii",
    "instance": "in",
    "ip": "ip",
    "is": "is",
    "key": "ke",
    "language": "la",
    "labeled": "lb",
    "level": "le",
    "live": "li",
    "loaded": "ld",
    "load": "lo",
    "lists": "ls",
    "latency": "lt",
    "max": "ma",
    "media": "md",
    "message": "me",
    "manifest": "mf",
    "mime": "mi",
    "midroll": "ml",
    "min": "mm",
    "manufacturer": "mn",
    "mode": "mp",
    "model": "mo",
    "mux": "mx",
    "ms": "ms",
    "newest": "ne",
    "name": "nm",
    "number": "no",
    "on": "on",
    "origin": "or",
    "os": "os",
    "paused": "pa",
    "playback": "pb",
    "producer": "pd",
    "percentage": "pe",
    "played": "pf",
    "previous": "pv",
    "program": "pg",
    "playhead": "ph",
    "plugin": "pi",
    "preroll": "pl",
    "playing": "pn",
    "poster": "po",
    "pip": "pp",
    "preload": "pr",
    "position": "ps",
    "part": "pt",
    "property": "py",
    "pop": "px",
    "plan": "pz",
    "rate": "ra",
    "requested": "rd",
    "rebuffer": "re",
    "rendition": "rf",
    "range": "rg",
    "remote": "rm",
    "ratio": "ro",
    "response": "rp",
    "request": "rq",
    "requests": "rs",
    "sample": "sa",
    "skipped": "sd",
    "session": "se",
    "shift": "sh",
    "seek": "sk",
    "stream": "sm",
    "source": "so",
    "sequence": "sq",
    "series": "sr",
    "status": "ss",
    "start": "st",
    "startup": "su",
    "server": "sv",
    "software": "sw",
    "severity": "sy",
    "tag": "ta",
    "tech": "tc",
    "text": "te",
    "target": "tg",
    "throughput": "th",
    "time": "ti",
    "total": "tl",
    "to": "to",
    "track": "tr",
    "title": "tt",
    "type": "ty",
    "upscaling": "ug",
    "universal": "un",
    "upscale": "up",
    "url": "ur",
    "user": "us",
    "variant": "va",
    "viewed": "vd",
    "video": "vi",
    "version": "ve",
    "view": "vw",
    "viewer": "vr",
    "width": "wd",
    "watch": "wa",
    "waiting": "wt"
  }

  ' ' //////////////////////////////////////////////////////////////
  ' ' UTILS METHODS
  ' ' //////////////////////////////////////////////////////////////

  prototype._floatSecsToMillis = function(secs as Float) as Integer 
    if secs = Invalid
      return Invalid
    else
      return Int(secs * 1000)
    end if
  end function

  prototype._min = function(a, b) as object
    if a = Invalid then a = 0
    if b = Invalid then b = 0

    if a < b
      return a
    else
      return b
    end if
  end function

  prototype._max = function(a, b) as object
    if a = Invalid then a = 0
    if b = Invalid then b = 0

    if a < b
      return b
    else
      return a
    end if
  end function

  prototype._safeDebugStr = function(value as dynamic) as String
    if value = Invalid
      return "Invalid"
    else if GetInterface(value, "ifArray") <> Invalid 
      ' you can only Join() arrays of strings, so stringify each item before joining 
      stringifiedValues = []
      for each item in value
        stringifiedValues.push(m._safeDebugStr(item))
      end for
      return "Array[" + stringifiedValues.join(",") + "]"
    else if GetInterface(value, "ifAssociativeArray") <> Invalid 
      return "Object" + FormatJson(value)
    else 
      return value.toStr()
    end if
  end function

  prototype._safeAdd = function(var, addValue) as object
    if var = Invalid
      return addValue
    else
      return var + addValue
    end if
  end function

  return prototype
end function
