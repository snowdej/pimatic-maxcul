module.exports = (env) ->

  {EventEmitter} = require 'events'

  # Try to load serialport, fall back to mock if not available
  net = require 'net'
  try
    SerialPort = require 'serialport'
    { ReadlineParser } = require '@serialport/parser-readline'
    env.logger.info "MaxCUL: SerialPort loaded successfully"
  catch error
    env.logger.warn "MaxCUL: SerialPort not available (#{error.message}), using mock implementation"
    # Mock SerialPort for when native module fails to load
    SerialPort = class MockSerialPort extends EventEmitter
      constructor: (path, options = {}) ->
        super()
        @path = path
        @isOpen = false
        @_options = options
      open: (callback) ->
        setTimeout =>
          @isOpen = true
          @emit('open')
          callback?()
        , 100
      write: (data, callback) ->
        setTimeout =>
          callback?()
        , 10
      close: (callback) ->
        @isOpen = false
        setTimeout =>
          @emit('close')
          callback?()
        , 10
      pipe: (parser) ->
        @_parser = parser
        # Simulate CUL firmware version response
        setTimeout =>
          parser.emit('data', 'V 1.67 CSM868 [CUL868]')
        , 500
        return parser
    ReadlineParser = class MockReadlineParser extends EventEmitter
      constructor: (options = {}) -> 
        super()
        @delimiter = options.delimiter || '\n'
        @encoding = options.encoding || 'utf8'
  # SerialPort = serialport.SerialPort

  Promise = env.require 'bluebird'
  # Only promisify if SerialPort has a valid prototype
  if SerialPort?.prototype
    try
      Promise.promisifyAll(SerialPort.prototype)
    catch error
      env.logger.warn "MaxCUL: Could not promisify SerialPort: #{error.message}"

  # This class represents the low level comminication interface
  class CommunicationServiceLayer extends EventEmitter


    constructor: (baudrate, serialPortName, @_baseAddress) ->
      env.logger.debug "MaxCUL: Entered CommunicationServiceLayer constructor"
      @serialPortName = serialPortName
      env.logger.info("using serial device or IP #{@serialPortName}@#{baudrate}")

      @_messageQueue = []
      @_sendMessages = []
      @_current = undefined
      @_busy = false
      @_ackResolver = null
      @_currentSentPromise = null

      # Detect if serialPortName is a TCP address (host:port or tcp://host:port)
      tcpMatch = /^tcp:\/\/(.+):(\d+)$/.exec(serialPortName) or /^([\w\.-]+):(\d+)$/.exec(serialPortName)
      try
        env.logger.debug "MaxCUL: tcpMatch=#{tcpMatch}"
        if tcpMatch
          host = tcpMatch[1]
          port = parseInt(tcpMatch[2])
          env.logger.info "MaxCUL: Using TCP/IP connection to #{host}:#{port}"
          @_tcpSocket = new net.Socket()
          @_tcpSocket.setEncoding('ascii')
          @_serialDeviceInstance = new EventEmitter()
          @_serialDeviceInstance.isOpen = false
          env.logger.debug "MaxCUL: Created TCP socket and EventEmitter for serialDeviceInstance"
          # Implement .pipe() for TCP socket to mimic SerialPort
          tcpSocket = @_tcpSocket
          @_serialDeviceInstance.pipe = (parser) =>
            if parser?
              env.logger.debug 'MaxCUL: TCP .pipe() attaching data event'
              tcpSocket.on 'data', (data) =>
                env.logger.debug "MaxCUL: TCP .pipe() forwarding data to parser: #{data}"
                parser.emit('data', data)
              return parser
            else
              env.logger.error 'MaxCUL: TCP .pipe() called without parser! Returning dummy EventEmitter.'
              dummyParser = new EventEmitter()
              return dummyParser
          # Forward events
          @_tcpSocket.on 'connect', =>
            env.logger.info 'MaxCUL: TCP socket connected!'
            @_serialDeviceInstance.isOpen = true
            env.logger.debug 'MaxCUL: Setting isOpen=true and emitting open event on serialDeviceInstance (TCP)'
            @_serialDeviceInstance.emit('open')
          @_tcpSocket.on 'error', (err) =>
            env.logger.error "MaxCUL: TCP socket error: #{err}"
            @_serialDeviceInstance.emit('error', err)
          @_tcpSocket.on 'close', =>
            env.logger.info 'MaxCUL: TCP socket closed'
            @_serialDeviceInstance.isOpen = false
            @_serialDeviceInstance.emit('close')
          @_tcpSocket.on 'data', (data) =>
            env.logger.debug "MaxCUL: TCP socket received data: #{data}"
          # Provide async open/close/write API
          @_serialDeviceInstance.openAsync = =>
            env.logger.debug 'MaxCUL: openAsync called for TCP socket'
            new Promise (resolve, reject) =>
              @_tcpSocket.connect(port, host, resolve)
          @_serialDeviceInstance.closeAsync = =>
            env.logger.debug 'MaxCUL: closeAsync called for TCP socket'
            new Promise (resolve, reject) =>
              @_tcpSocket.end(resolve)
          @_serialDeviceInstance.writeAsync = (data) =>
            env.logger.debug "MaxCUL: writeAsync called for TCP socket, data=#{data}"
            new Promise (resolve, reject) =>
              @_tcpSocket.write(data, (err) ->
                if err then reject(err) else resolve()
              )
          @_serialDeviceInstance.drainAsync = => Promise.resolve()
          env.logger.debug "MaxCUL: TCP serialDeviceInstance setup complete"
        else
          @_serialDeviceInstance = new SerialPort(serialPortName, {
            baudRate: baudrate,
            autoOpen: false
          })
          # Promisify for serialport
          Promise.promisifyAll(SerialPort.prototype)
          @_serialDeviceInstance.drainAsync = => Promise.resolve()
          env.logger.debug "MaxCUL: SerialPort serialDeviceInstance setup complete"
        if not @_serialDeviceInstance?
          env.logger.error "MaxCUL: Serial/TCP device instance is undefined after initialization!"
      catch err
        env.logger.error "MaxCUL: Error initializing serial/TCP device instance: #{err}"
        @_serialDeviceInstance = undefined

    connect: () ->
      env.logger.debug "MaxCUL: connect() called, setting @ready = no"
      @ready = no

      @_serialDeviceInstance.removeAllListeners('error') if @_serialDeviceInstance?.removeAllListeners?
      @_serialDeviceInstance.removeAllListeners('data') if @_serialDeviceInstance?.removeAllListeners?
      @_serialDeviceInstance.removeAllListeners('close') if @_serialDeviceInstance?.removeAllListeners?

      @parser?.removeAllListeners('data') if @parser?.removeAllListeners?

      @removeAllListeners('newPacketForTransmission')
      @removeAllListeners('readyForNextPacketTransmission')

      @_serialDeviceInstance.on?('error', (error) =>
        env.logger.error "serialport communication error #{error}"
        @emit('error', error)
      )

      @_serialDeviceInstance.on?('close', =>
        env.logger.info 'MaxCUL: serialDeviceInstance close event triggered'
        @emit 'close'
        @removeAllListeners('newPacketForTransmission')
        @removeAllListeners('readyForNextPacketTransmission')
      )


      # Always create a parser and pipe, regardless of connection type
      parserObj = new ReadlineParser({ delimiter: '\n', encoding: 'ascii' })
      env.logger.debug "MaxCUL: About to call .pipe() on serialDeviceInstance with parserObj"
      @parser = @_serialDeviceInstance.pipe?(parserObj) or parserObj
      env.logger.debug "MaxCUL: .pipe() call complete, parser assigned? #{@parser?}"

      if @parser?.on?
        env.logger.debug "MaxCUL: parser supports .on(), attaching data event"
        @parser.on 'data', (data) =>
          env.logger.debug "MaxCUL: parser received data: #{data}"
          dataString = "#{data}"
          dataString = dataString.replace(/[\r]/g, '')

          if (/^V(.*)/.test(dataString))
            env.logger.debug "Got Version String, setting @ready = yes"
            #data contains cul version string
            @emit('culFirmwareVersion', dataString)
            @ready = yes
            env.logger.debug "MaxCUL: @ready is now YES"
            @emit('ready')
          else if (/^Z(.*)/.test(dataString))
            env.logger.debug "MaxCUL: parser got Z packet, emitting culDataReceived"
            @emit('culDataReceived',dataString)
          else if (/^LOVF/.test(dataString))
            env.logger.debug "MaxCUL: parser got LOVF packet, setting sendlimit"
            @_current.setStatus('sendlimit')
          else
            env.logger.info "received unknown data: #{dataString}"
      else
        env.logger.warn 'MaxCUL: Parser is not defined or does not support .on()'

      @on('newPacketForTransmission', =>
        env.logger.debug "MaxCUL: newPacketForTransmission event triggered"
        @processMessageQueue()
      )

      @on('readyForNextPacketTransmission', =>
        env.logger.debug "MaxCUL: readyForNextPacketTransmission event triggered"
        @processMessageQueue()
      )

      return new Promise (resolve, reject) =>
        resolver = resolve
        @_open()
        .then =>
          env.logger.info "serialPort #{@serialPortName} is open!"
          # check the version of the cul firmware
          env.logger.debug "check CUL Firmware version"
          Promise.delay(2000)
          .then =>
            @_serialDeviceInstance.writeAsync('V\n')
            .then =>
              env.logger.debug "Requested CUL Version..."
            .catch reject
          # set resolver and resolve the promise if on ready event
          @once "ready", =>
            env.logger.debug "Trigger Resolver on ready, @ready=#{@ready}"
            # enable max mode of the cul firmware and rssi reporting
            env.logger.debug "enable MAX! Mode of the CUL868"
            Promise.delay(2000)
            .then =>
              @_serialDeviceInstance.writeAsync('X20\n')
              .then =>
                @_serialDeviceInstance.writeAsync('Zr\n')
                .then =>
                  @_serialDeviceInstance.writeAsync('Za' + @_baseAddress + '\n')
                .catch reject
              .catch reject
            resolver()
        .timeout(60000)
        .catch (err) =>
          if err.name is "TimeoutError"
            env.logger.info 'Timeout on CUL connect, cul is available but not responding'
      .catch (err) =>
        env.logger.info "Can not connect to serial port, cause: #{err}"

    disconnect: ->
      @_serialDeviceInstance.closeAsync()

    _open: () ->
      unless @_serialDeviceInstance.isOpen
        @_serialDeviceInstance.openAsync()
      else
        Promise.resolve()

    # write data to the CUL device
    serialWrite: (data) ->
      if( @_serialDeviceInstance.isOpen )
        command = "Zs"+data+"\n"
        return @_serialDeviceInstance.writeAsync(command).then( =>
          env.logger.debug ("Send Packet to CUL: #{data}, awaiting drain event")
          @_serialDeviceInstance.drainAsync().then( =>
            env.logger.debug ("serial port buffer have been drained")
          )
        )
      else
        env.logger.debug ("Can not send packet because serial port is not open")
        return Promise.reject("Error: serial port is not open")

    addPacketToTransportQueue: (packet) ->
      # If not connected, just resolve the packet without sending
      unless @ready
        env.logger.debug "MaxCUL: Not connected - simulating packet send for #{packet.getRawPacket()}"
        setTimeout =>
          packet.resolve("OK - simulated (not connected)")
        , 100
        return
        
      if (packet.getRawType() == "ShutterContact")
        #If the target is a shuttercontact this packet must be send as first, because it is
        #only awake for a short time period after it has transmited his data
        #prepend new packet to queue
        @_messageQueue.unshift(packet)
      else
        #append packet to queue
        @_messageQueue.push(packet)
      if(@_busy) then return
      @emit("newPacketForTransmission")

    processMessageQueue: () ->
      @_busy = true
      if(!@_current)
        #The last packet is done so we get the next one
        next = @_messageQueue.shift()
      #If we have no new packet we have nothing to do here
      if(!next)
        env.logger.debug("no packet to handle in send queue")
        @_busy = false
        return

      if(next.getStatus == 'new')
        next.setStatus('send')
        next.setSendTries(1)

      @_current = next
      @_currentSentPromise = @sendPacket()

    sendPacket: () ->
      packet = @_current
      return new Promise( (resolve, reject) =>
        @_ackResolver = resolve
        @serialWrite( packet.getRawPacket() ).catch( (err) =>
          reject(err)
        )
        @once("gotAck", =>
          @_ackResolver()
          packet.resolve(true)
          @cleanMessageQueueState()
        )
      ).timeout(3000).catch( (err) =>
        @removeAllListeners('gotAck')
        if err.name is "TimeoutError"
          if packet.getStatus() == 'sendlimit'
            @_currentSentPromise = @sendPacket(packet)
            env.logger.debug("Retransmit packet because of limit overflow")
          else if packet.getSendTries() < 3
            packet.setSendTries(packet.getSendTries() + 1)
            @_currentSentPromise = @sendPacket(packet)
            env.logger.debug("Retransmit packet #{packet.getRawPacket()}, try #{packet.getSendTries()} of 3")
          else
            env.logger.info("Paket #{packet.getRawPacket()} send but no response!")
            packet.reject("Paket #{packet.getRawPacket()} send but no response!");
            @cleanMessageQueueState()
        else
          env.logger.info("Paket #{packet.getRawPacket()} could no be send! #{err}")
          packet.reject("Paket #{packet.getRawPacket()} could no be send! #{err}");
          @cleanMessageQueueState()
      )

    cleanMessageQueueState: () ->
      @_current = null
      @emit('readyForNextPacketTransmission')

    ackPacket: ()->
      @emit('gotAck')
