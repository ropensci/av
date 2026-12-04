context("Convert Video")

test_that("Set log level", {
  av_log_level(16)
  expect_equal(av_log_level(), 16)
})

q <- 1
n <- 50
framerate <- 10
width <- 640 * q
height <- 480 * q
png_path <- file.path(tempdir(), "frame%03d.png")
png_files <- sprintf(png_path, 1:n)
wonderland <- system.file('samples/Synapsis-Wonderland.mp3', package='av', mustWork = TRUE)

# If libx264 is available, it is usually the default.
# Note that it is not available for libavfilter-free-devel in Fedora
has_libx264 <- "libx264" %in% av_muxers()$video

test_that("convert images into video formats", {
  png(png_path, width = width, height = height, res = 72 * q)
  par(ask = FALSE)
  for(i in 1:n){
    hist(rnorm(100, mean = i), main = paste("histogram with mean", i))
  }
  dev.off()
  for(ext in c("mkv", "mp4", "mov", "flv", "gif")){
    filename <- paste0("test.", ext)
    av::av_encode_video(png_files, filename, framerate = framerate, verbose = FALSE)
    expect_true(file.exists(filename))
    info <- av_media_info(filename)

    expect_equal(info$video$width, width)
    expect_equal(info$video$height, height)
    if(has_libx264){
      expect_equal(info$video$codec, switch(ext, gif='gif', flv='flv', 'h264'))
    }
    expect_equal(info$video$framerate, framerate)

    # Gif doesn't have video metadata (duration)
    if(ext != 'gif'){
      expect_equal(info$duration, n / framerate)

      # Test converting video to video
      av_video_convert(filename, 'test2.mp4', verbose = FALSE)
      info <- av_media_info('test2.mp4')
      unlink('test2.mp4')
      expect_equal(info$video$width, width)
      expect_equal(info$video$height, height)
      expect_equal(info$video$framerate, framerate)
      expect_null(info$audio)
    }
    unlink(filename)
  }
})

test_that("av_video_convert applies a filter to an odd-sized GIF", {
  input <- tempfile(fileext = ".gif")
  output <- tempfile(fileext = ".mov")

  tryCatch({
    av_capture_graphics({
      graphics::par(mar = rep(0, 4))
      for (color in c("red", "green", "blue")) {
        graphics::plot.new()
        graphics::rect(0, 0, 1, 1, col = color, border = NA)
      }
    }, output = input, width = 63, height = 47, framerate = 2, verbose = FALSE)
    info <- av_media_info(input)
    expect_equal(c(info$video$width, info$video$height), c(63, 47))

    av_video_convert(input, output, verbose = FALSE,
                     vfilter = "scale=iw*2:ih*2")
    info <- av_media_info(output)
    expect_equal(c(info$video$width, info$video$height), c(126, 94))
  }, finally = unlink(c(input, output)))
})

test_that("libx264 reports odd dimensions and accepts padded frames", {
  encoders <- av_encoders()
  skip_if_not(any(encoders$name == "libx264" &
                  encoders$format %in% "yuv420p"))

  frame <- tempfile(fileext = ".png")
  output <- tempfile(fileext = ".mp4")
  tryCatch({
    grDevices::png(frame, width = 63, height = 47)
    tryCatch({
      graphics::par(mar = rep(0, 4))
      graphics::plot.new()
      graphics::rect(0, 0, 1, 1, col = "red", border = NA)
    }, finally = grDevices::dev.off())
    input <- rep(frame, 2)

    expect_error(
      av_encode_video(input, output, codec = "libx264", verbose = FALSE),
      "libx264 requires even dimensions for yuv420p",
      fixed = TRUE
    )
    av_encode_video(input, output, codec = "libx264", verbose = FALSE,
                    vfilter = "pad=ceil(iw/2)*2:ceil(ih/2)*2")
    info <- av_media_info(output)
    expect_equal(c(info$video$width, info$video$height), c(64, 48))
  }, finally = unlink(c(frame, output)))
})

test_that("ProRes encoding can select a pixel format with alpha", {
  skip_if_not("prores_ks" %in% av_encoders()$name)

  frame <- tempfile(fileext = ".png")
  output <- tempfile(fileext = ".mov")
  tryCatch({
    grDevices::png(frame, width = 32, height = 32, bg = "transparent")
    tryCatch({
      graphics::par(mar = rep(0, 4))
      graphics::plot.new()
      graphics::rect(0, 0, 1, 1, col = grDevices::rgb(1, 0, 0, 0.5),
                     border = NA)
    }, finally = grDevices::dev.off())
    input <- rep(frame, 2)

    expect_error(
      av_encode_video(input, output, codec = "prores_ks", verbose = FALSE,
                      pixel_format = "unknown_format"),
      "Unknown pixel format"
    )
    expect_error(
      av_encode_video(input, output, codec = "prores_ks", verbose = FALSE,
                      pixel_format = "gray"),
      "Codec 'prores_ks' does not support pixel format 'gray'"
    )
    expect_false(file.exists(output))

    av_encode_video(input, output, codec = "prores_ks", verbose = FALSE)
    expect_identical(av_media_info(output)$video$format, "yuv422p10le")
    av_encode_video(input, output, codec = "prores_ks", verbose = FALSE,
                    pixel_format = "yuva444p10le")
    expect_match(av_media_info(output)$video$format, "^yuva444p")
  }, finally = unlink(c(frame, output)))
})

test_that("audio sampling works", {
  for(ext in c("mkv", "mp4", "mov", "flv")){
    filename <- paste0("test.", ext)
    if(ext == 'mkv' && grepl("(Fedora|Rocky|Red Hat)", osVersion)){
      # libavfilter-free-devel only supports certain audio bitrates
      wonderland <- av_audio_convert(wonderland, tempfile(fileext = '.mka'), sample_rate = 48000, verbose = FALSE)
    }
    input_rate <- av_media_info(wonderland)$audio$sample_rate
    av::av_encode_video(png_files, filename, framerate = framerate, verbose = FALSE, audio = wonderland)
    expect_true(file.exists(filename))
    info <- av_media_info(filename)

    expect_equal(info$video$width, width)
    expect_equal(info$video$height, height)
    if(has_libx264){
      expect_equal(info$video$codec, switch(ext, flv='flv', 'h264'))
    }
    expect_equal(info$video$framerate, framerate)

    expect_equal(info$audio$channels, 2)
    expect_equal(info$audio$sample_rate, input_rate)

    # Audio stream may slightly alter the duration, 5% margin
    expect_equal(info$duration, n / framerate, tolerance = 0.05)

    # Test converting video to video
    av_video_convert(filename, 'test2.mp4', verbose = FALSE)
    info <- av_media_info('test2.mp4')
    unlink('test2.mp4')
    expect_equal(info$video$width, width)
    expect_equal(info$video$height, height)
    expect_equal(info$video$framerate, framerate)

    expect_equal(info$audio$channels, 2)
    expect_equal(info$audio$sample_rate, input_rate)

    # Audio stream may slightly alter the duration, 5% margin
    expect_equal(info$duration, n / framerate, tolerance =  0.05)

    # Cleanup
    unlink(filename)
  }
})

test_that("WebM resamples 44.1 kHz audio for Opus", {
  muxers <- av_muxers()
  webm <- muxers[muxers$name == "webm", ]
  skip_if(!any(webm$audio == "libopus" & !is.na(webm$video), na.rm = TRUE),
          "WebM encoding with libopus is unavailable")

  expect_equal(av_media_info(wonderland)$audio$sample_rate, 44100)
  output <- tempfile(fileext = ".webm")
  decoded_audio <- tempfile(fileext = ".wav")
  tryCatch({
    av_encode_video(png_files[1:20], output, framerate = 10,
                    audio = wonderland, verbose = FALSE)
    expect_equal(av_media_info(output)$audio$sample_rate, 48000)
    av_audio_convert(output, decoded_audio, verbose = FALSE)
    expect_lt(abs(av_media_info(decoded_audio)$duration - 2), 0.15)
  }, finally = unlink(c(output, decoded_audio)))
})

test_that("fractional framerates work", {
  framerate <- 1/5
  av::av_encode_video(png_files, 'test.mp4', framerate = framerate, verbose = FALSE)
  info <- av_media_info('test.mp4')
  unlink('test.mp4')

  expect_equal(info$video$framerate, framerate)
  expect_equal(info$duration, length(png_files) / framerate)

})

test_that("speed up/down filters", {
  for (x in c(0.1, 0.5, 2, 10)){
    framerate <- 25
    filter <- sprintf("setpts=%s*PTS", as.character(x))
    av::av_encode_video(png_files, 'speed.mp4', framerate = framerate, vfilter = filter, verbose = FALSE)
    info <- av_media_info('speed.mp4')
    unlink('speed.mp4')
    expect_equal(info$video$framerate, (framerate / x))
    expect_equal(info$duration, length(png_files) / (framerate / x))
  }
})

test_that("test error handling", {
  wrongfile <- system.file('DESCRIPTION', package='av')
  file.copy(wrongfile, tmp <- tempfile(fileext = '.png'))
  unlink("video.mp4")
  expect_error(av_encode_video(wrongfile, verbose = FALSE), "input")
  expect_false(file.exists("video.mp4"))
  expect_error(av_encode_video(tmp, verbose = -8), "input")
  expect_false(file.exists("video.mp4"))
  expect_error(av_encode_video(png_files, vfilter = "doesnontexist", verbose = -8), "filter")
  expect_false(file.exists("video.mp4"))

  # Test missing stream
  expect_error(av_encode_video(png_files, audio = png_files[1]), "audio")
  expect_false(file.exists("video.mp4"))
  expect_error(av_encode_video(wonderland), "video")
  expect_false(file.exists("video.mp4"))

  # Test time limit
  setTimeLimit(cpu = 2, transient = TRUE)
  timings <- system.time(expect_error(av_encode_video(rep(png_files, 100), verbose = FALSE), "time"))
  setTimeLimit()
  expect_lt(timings[['sys.self']], 2.5)
  expect_equal(get_open_handles(), 0)
})
