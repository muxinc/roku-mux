Function TestSuite__ViewRobustness() as Object
  this = BaseTestSuite()
  this.Name = "ViewRobustness"

  this.SetUp = ViewRobustness_SetUp
  this.TearDown = ViewRobustness_TearDown

  this.addTest("ViewRobustness [1] No View Started", TestCase__MuxAnalytics_ViewRobustness_no_start_1, ViewRobustness_SetUp)
  this.addTest("ViewRobustness [2] No View Started", TestCase__MuxAnalytics_ViewRobustness_no_start_2)
  this.addTest("ViewRobustness [3] No View Started", TestCase__MuxAnalytics_ViewRobustness_no_start_3)
  this.addTest("ViewRobustness [1] Client Started", TestCase__MuxAnalytics_ViewRobustness_client_start_1)
  this.addTest("ViewRobustness [2] Client Started", TestCase__MuxAnalytics_ViewRobustness_client_start_2)
  this.addTest("ViewRobustness [3] Client Started", TestCase__MuxAnalytics_ViewRobustness_client_start_3)
  this.addTest("ViewRobustness [4] Client Started", TestCase__MuxAnalytics_ViewRobustness_client_start_4)
  this.addTest("ViewRobustness [5] Client Started", TestCase__MuxAnalytics_ViewRobustness_client_start_5)
  this.addTest("ViewRobustness [6] Client Started", TestCase__MuxAnalytics_ViewRobustness_client_start_6)
  this.addTest("ViewRobustness [7] Client Started", TestCase__MuxAnalytics_ViewRobustness_client_start_7)
  this.addTest("ViewRobustness [1] Internally Started", TestCase__MuxAnalytics_ViewRobustness_internal_start_1,ViewRobustness_SetUp)
  this.addTest("ViewRobustness [2] Internally Started", TestCase__MuxAnalytics_ViewRobustness_internal_start_2, ViewRobustness_SetUp)
  this.addTest("ViewRobustness [3] Internally Started", TestCase__MuxAnalytics_ViewRobustness_internal_start_3, ViewRobustness_SetUp)
  this.addTest("ViewRobustness [4] Internally Started", TestCase__MuxAnalytics_ViewRobustness_internal_start_4, ViewRobustness_SetUp)
  this.addTest("ViewRobustness [5] Internally Started", TestCase__MuxAnalytics_ViewRobustness_internal_start_5, ViewRobustness_SetUp)
  this.addTest("ViewRobustness [6] Internally Started", TestCase__MuxAnalytics_ViewRobustness_internal_start_6, ViewRobustness_SetUp)
  this.addTest("ViewRobustness [7] Internally Started", TestCase__MuxAnalytics_ViewRobustness_internal_start_7, ViewRobustness_SetUp)
  this.addTest("ViewRobustness [8] Internally Started", TestCase__MuxAnalytics_ViewRobustness_internal_start_8, ViewRobustness_SetUp)
  this.addTest("ViewRobustness [9] Internally Started", TestCase__MuxAnalytics_ViewRobustness_internal_start_9, ViewRobustness_SetUp)
  this.addTest("ViewRobustness [10] Internally Started", TestCase__MuxAnalytics_ViewRobustness_internal_start_10, ViewRobustness_SetUp)
  this.addTest("ViewRobustness [10] Internally Ended", TestCase__MuxAnalytics_ViewRobustness_internal_end_1)
  this.addTest("ViewRobustness cumulative playing time excludes startup and rebuffer", TestCase__MuxAnalytics_ViewRobustness_playing_time_excludes_startup_and_rebuffer)
  this.addTest("ViewRobustness rebuffer duration grows only while a rebuffer is open", TestCase__MuxAnalytics_ViewRobustness_rebuffer_duration_only_while_rebuffering)
  this.addTest("ViewRobustness no rebuffer fields without a rebuffer", TestCase__MuxAnalytics_ViewRobustness_no_rebuffer_fields_without_rebuffer)
  this.addTest("ViewRobustness rebuffer fields after a manual rebuffer", TestCase__MuxAnalytics_ViewRobustness_rebuffer_fields_after_manual_rebuffer)
  this.addTest("ViewRobustness player_init_time keeps epoch ms precision", TestCase__MuxAnalytics_ViewRobustness_player_init_time_precision)

  return this
End Function

Sub ViewRobustness_SetUp()
  m.fakeConnection = FakeConnection()
  m.fakePort = FakePort()
  m.fakeTimer = FakeTimer()
  m.fakeAppInfo = FakeAppInfo()
  m.fakeAppConfig = {
    MAX_BEACON_SIZE: 10,
    MAX_QUEUE_LENGTH: 100,
    MAX_VIDEO_POSITION_JUMP: 1500,
    HTTP_RETRIES: 1,
    BASE_TIME_BETWEEN_BEACONS: 1000,
    HEARTBEAT_INTERVAL: 10,
    POSITION_TIMER_INTERVAL: 1,
    SEEK_THRESHOLD: 1500,
    USE_RANDOM_MUX_VIEWER_ID: false
  }
  m.fakeCustomerConfig = {
    property_key: "UNIT_TEST_PROPERTY_KEY"
  }
  m.fakeSGNodeEvent = FakeRoSGNodeEvent()
  m.SUT = MuxAnalytics()
  m.SUT.heartbeatTimer = FakeTimer()
  m.SUT.video = FakeVideo()
End Sub

Sub ViewRobustness_TearDown()
End Sub

Function TestCase__MuxAnalytics_ViewRobustness_no_start_1() as String
  ' Check we are not in a view when library starts
  ' GIVEN
  ' WHEN
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
  ' THEN
  return m.assertFalse(m.SUT._inView)
End Function

Function TestCase__MuxAnalytics_ViewRobustness_no_start_2() as String
  ' Check values are as expected
  ' GIVEN
  ' WHEN
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
  ' THEN
  return m.assertInvalid(m.SUT._viewSequence)
End Function

Function TestCase__MuxAnalytics_ViewRobustness_no_start_3() as String
  ' Check only a playready event has been sent
  ' GIVEN
  ' WHEN
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
  ' THEN
  return m.assertEqual(1, m.SUT._eventQueue.count())
End Function

Function TestCase__MuxAnalytics_ViewRobustness_client_start_1() as String
  'If the client calls view start, internal calls to endView will be ignored. Only a
  ' client call to end view will actually end the view.

  ' GIVEN
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
  m.SUT.videoViewChangeHandler("start")
  ' WHEN
  m.SUT._endView()
  ' THEN
  return m.assertEqual(true, m.SUT._inView)
End Function

Function TestCase__MuxAnalytics_ViewRobustness_client_start_2() as String
   'If the client calls view start, internal calls to endView will be ignored. Only a
  ' client call to end view will actually end the view. This also checks internal calls to startView
  ' GIVEN
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
  m.SUT.videoViewChangeHandler("start")
  ' WHEN
  m.SUT._startView()
  m.SUT._endView()
  ' THEN
  return m.assertEqual(true, m.SUT._inView)
End Function

Function TestCase__MuxAnalytics_ViewRobustness_client_start_3() as String
   'If the client calls view start, internal calls to endView will be ignored. Only a
  ' client call to end view will actually end the view. This also checks internal calls to startView

  ' GIVEN
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
  m.SUT.videoViewChangeHandler("start")
  ' WHEN
  m.SUT._endView()
  m.SUT._startView()
  ' THEN
  return m.assertEqual(true, m.SUT._inView)
End Function

Function TestCase__MuxAnalytics_ViewRobustness_client_start_4() as String
   'If the client calls view start, internal calls to endView will be ignored. Only a
  ' client call to end view will actually end the view. This also checks internal calls to startView
  ' GIVEN
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
m.SUT.videoViewChangeHandler("start")
  ' WHEN
  m.SUT._endView()
  m.SUT._endView()
  m.SUT._startView()
  m.SUT._startView()
  ' THEN
  return m.assertTrue(m.SUT._inView)
End Function

Function TestCase__MuxAnalytics_ViewRobustness_client_start_5() as String
   'If the client calls view start, internal calls to endView will be ignored.
  ' Now check that a Client call to end will acutally end the view'
  ' GIVEN
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
m.SUT.videoViewChangeHandler("start")
  ' WHEN
  m.SUT._endView()
  m.SUT._endView()
  m.SUT._startView()
  m.SUT._startView()
  m.SUT._endView()
  m.SUT._endView()
  ' THEN
  return m.assertTrue(m.SUT._inView)
End Function

Function TestCase__MuxAnalytics_ViewRobustness_client_start_6() as String
   'If the client calls view start, internal calls to endView will be ignored.
  ' Now check that a Client call to end will acutally end the view'
  ' GIVEN
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
m.SUT.videoViewChangeHandler("start")
  ' WHEN
  m.SUT.videoViewChangeHandler("end")
  ' THEN
  return m.assertFalse(m.SUT._inView)
End Function

Function TestCase__MuxAnalytics_ViewRobustness_client_start_7() as String
   'If the client calls view start, internal calls to endView will be ignored.
  ' Now check that a Client call to end will acutally end the view' Notice that viewSequence is 1 not zero
  ' because view start calls a view start event'
  ' GIVEN
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
  ' WHEN
m.SUT.videoViewChangeHandler("start")
  ' THEN
  return m.assertEqual(1, m.SUT._viewSequence)
End Function

Function TestCase__MuxAnalytics_ViewRobustness_internal_start_1() as String
  ' If the user does not control starting the view. The library will base it on view control'
  ' GIVEN
  m.SUT._clientOperatedStartAndEnd = false
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
  ' WHEN
  m.SUT.videoControlChangeHandler("play")
  ' THEN
  return m.assertTrue(m.SUT._inView)
End Function

Function TestCase__MuxAnalytics_ViewRobustness_internal_start_2() as String
  ' If the user does not control starting the view. The library will base it on view control'
  ' check that control=stop takes us out the view'
  ' GIVEN
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
  m.SUT.videoControlChangeHandler("play")
  ' WHEN
  m.SUT.videoControlChangeHandler("stop")
  ' THEN
  return m.assertFalse(m.SUT._inView)
End Function

Function TestCase__MuxAnalytics_ViewRobustness_internal_start_3() as String
  ' Once we end a view. Check event queue has one viewstart and one viewend
  ' GIVEN
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
  m.SUT.videoControlChangeHandler("play")
  ' WHEN
  m.SUT.videoControlChangeHandler("stop")

  if m.SUT._eventQueue.count() < 4
    return m.assertEqual(0, "Not enough events in eventQueue")
  endif

  result = m.SUT._eventQueue[1].event + m.SUT._eventQueue[2].event + m.SUT._eventQueue[3].event
  ' THEN
  return m.assertEqual("viewstartplayviewend", result)
End Function

Function TestCase__MuxAnalytics_ViewRobustness_internal_start_4() as String
  ' Client sending a viewend event should not matter if they havent started a view
  ' GIVEN
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
  m.SUT.videoControlChangeHandler("play")
  ' WHEN
  m.SUT.videoViewChangeHandler("end")
  ' THEN
  return m.assertTrue(m.SUT._inView)
End Function

Function TestCase__MuxAnalytics_ViewRobustness_internal_start_5() as String
  ' Client sending a viewend event should not matter if they havent started a view
  ' even if they send it twice'
  ' GIVEN
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
  m.SUT.videoControlChangeHandler("play")
  ' WHEN
  m.SUT.videoViewChangeHandler("end")
  m.SUT.videoViewChangeHandler("end")
  ' THEN
  return m.assertTrue(m.SUT._inView)
End Function

Function TestCase__MuxAnalytics_ViewRobustness_internal_start_6() as String
  ' Client sending a viewend event should not matter if they havent started a view
  ' But that should not prevent the library from closing the view internally
  ' GIVEN
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
  m.SUT.videoControlChangeHandler("play")
  m.SUT.videoViewChangeHandler("end")
  m.SUT.videoViewChangeHandler("end")
  ' WHEN
  m.SUT.videoControlChangeHandler("stop")
  ' THEN
  return m.assertFalse(m.SUT._inView)
End Function

Function TestCase__MuxAnalytics_ViewRobustness_internal_start_7() as String
  ' Two internal starts should only launch the view once
  ' GIVEN
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
  m.SUT.videoControlChangeHandler("play")
  ' WHEN
  m.SUT.videoControlChangeHandler("play")
  ' THEN
  'four events playerready, viewstart, play event and play event again'
  return m.assertEqual(4, m.SUT._eventQueue.count())
End Function

Function TestCase__MuxAnalytics_ViewRobustness_internal_start_8() as String
  ' Two internal starts should only launch the view once
  ' just check the events are as expected
  ' GIVEN
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
  m.SUT.videoControlChangeHandler("play")
  ' WHEN
  m.SUT.videoControlChangeHandler("play")
  ' THEN

  if m.SUT._eventQueue.count() < 2
    return m.assertEqual(0, "Not enough events in eventQueue")
  endif

  result = m.SUT._eventQueue[0].event + m.SUT._eventQueue[1].event
  return m.assertEqual("playerreadyviewstart", result)
End Function

Function TestCase__MuxAnalytics_ViewRobustness_internal_start_9() as String
  ' Two internal starts should only launch the view once
  ' why not test 3
  ' GIVEN
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
  m.SUT.videoControlChangeHandler("play")
  m.SUT.videoControlChangeHandler("play")
  ' WHEN
  m.SUT.videoControlChangeHandler("play")
  ' THEN
  'five events playerready, viewstart, play event, play event and play event again'
  return m.assertEqual(5, m.SUT._eventQueue.count())
End Function

Function TestCase__MuxAnalytics_ViewRobustness_internal_start_10() as String
  ' Two internal starts should only launch the view once
  ' Check view watch time is initialised to zero
  ' GIVEN
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
  m.SUT.videoControlChangeHandler("play")
  m.SUT.videoControlChangeHandler("play")
  ' WHEN
  m.SUT.videoControlChangeHandler("play")
  ' THEN
  return m.assertEqual(0, m.SUT._viewWatchTime)
End Function

Function TestCase__MuxAnalytics_ViewRobustness_internal_end_1() as String
  ' Check events are as expected with an internal start then end

  ' GIVEN
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
  m.SUT.videoControlChangeHandler("play")
  ' WHEN
  m.SUT.videoControlChangeHandler("stop")
  ' THEN
  result = m.SUT._eventQueue[1].event + m.SUT._eventQueue[2].event + m.SUT._eventQueue[3].event
  return m.assertEqual("viewstartplayviewend", result)
End Function

Function TestCase__MuxAnalytics_ViewRobustness_playing_time_excludes_startup_and_rebuffer() as String
  m.SUT.video_state = "playing"
  m.SUT._viewWatchTime = 0
  m.SUT._viewStartTimestamp = 1
  m.SUT._viewTimeToFirstFrame = 1000
  m.SUT._viewRebufferDuration = 4000
  m.SUT._contentPlaybackTime = 10000
  m.SUT._totalAdWatchTime = 2000

  m.SUT._updateTotalWatchTime()

  if m.SUT._viewWatchTime <> 15000
    return m.assertEqual(15000, m.SUT._viewWatchTime)
  end if

  return m.assertEqual(12000, m.SUT._cumulativePlayingTime)
End Function


Function TestCase__MuxAnalytics_ViewRobustness_rebuffer_duration_only_while_rebuffering() as String
  timer = FakeTimer()
  timer.duration = 0.25
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, timer, FakePort())
  m.SUT._viewRebufferDuration = 0
  m.SUT._viewWatchTime = 10000
  m.SUT._Flag_atLeastOnePlayEventForContent = true
  m.SUT.video_state = "buffering"

  m.SUT._setBufferingMetrics()
  if m.SUT._viewRebufferDuration <> 0
    return m.assertEqual(0, m.SUT._viewRebufferDuration)
  end if

  m.SUT._Flag_RebufferingStarted = true
  m.SUT._setBufferingMetrics()
  return m.assertEqual(250, Int(m.SUT._viewRebufferDuration))
End Function

Function TestCase__MuxAnalytics_ViewRobustness_no_rebuffer_fields_without_rebuffer() as String
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
  m.SUT._viewRebufferCount = 0
  m.SUT._viewRebufferDuration = 0

  props = m.SUT._getDynamicProperties()
  result = m.assertInvalid(props.view_rebuffer_count)
  if result <> "" then return result
  return m.assertInvalid(props.view_rebuffer_duration)
End Function

Function TestCase__MuxAnalytics_ViewRobustness_rebuffer_fields_after_manual_rebuffer() as String
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
  m.SUT._viewRebufferCount = 0
  m.SUT._viewRebufferDuration = 0

  m.SUT.rebufferStartHandler()
  m.SUT.rebufferEndHandler()
  props = m.SUT._getDynamicProperties()
  result = m.assertEqual(1, props.view_rebuffer_count)
  if result <> "" then return result
  return m.assertEqual(0, props.view_rebuffer_duration)
End Function

Function TestCase__MuxAnalytics_ViewRobustness_player_init_time_precision() as String
  m.SUT.init(m.fakeAppInfo, m.fakeAppConfig, m.fakeCustomerConfig, m.fakeTimer, m.fakeTimer, FakePort())
  epochMs = 1765900800123&
  expected = 0.0# + epochMs
  result = m.assertEqual(expected, m.SUT._toEpochMs("1765900800123"))
  if result <> "" then return result
  result = m.assertEqual(expected, m.SUT._toEpochMs(expected))
  if result <> "" then return result
  result = m.assertEqual(expected, m.SUT._toEpochMs(epochMs))
  if result <> "" then return result
  return m.assertInvalid(m.SUT._toEpochMs("not a number"))
End Function
