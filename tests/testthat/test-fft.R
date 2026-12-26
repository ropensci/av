context("Read raw audio")

demo_audio <- system.file('samples/demo-audio.mp3', package='av')

test_that("Audio FFT", {
  extensions <- c("wav", "mkv", "ac3", "flac")
  av_log_level(16) # muffle some warnings about ac3 vbr
  for(ext in extensions){
    filename <- paste0('demo-audio.', ext)
    # libopus on fedora does not do support input sample_rate 44100
    av_audio_convert(demo_audio, filename, verbose = FALSE, sample_rate = 48000)
    data <- read_audio_fft(filename, window = hanning(2048))
    expect_equal(dim(data)[1], 1024)
    expect_equal(dim(data)[2], 2813, tol = 0.001)
    unlink(filename)
  }
})

test_that("FFT duration includes the last packet", {
  filename <- tempfile(fileext = '.wav')
  on.exit(unlink(filename))
  # FFmpeg reads an 8kHz wav file in packets of up to 0.256 sec
  av_audio_convert(wonderland, filename, sample_rate = 8000, total_time = 3, verbose = FALSE)
  bin <- read_audio_bin(filename)
  fft <- read_audio_fft(filename)
  expect_equal(attr(fft, 'duration'), length(bin) / attr(bin, 'channels') / 8000)
})

test_that("FFT time cutting",{
  fft_orig <- read_audio_fft(demo_audio)
  fft0 <- read_audio_fft(demo_audio, start_time = 0, end_time = 10)
  fft1 <- read_audio_fft(demo_audio, start_time = 10, end_time = 20)
  fft2 <- read_audio_fft(demo_audio, start_time = 10, end_time = 100)

  expect_equal(ncol(fft0), ncol(fft_orig)/3, tol = 0.01)
  expect_equal(ncol(fft1), ncol(fft_orig)/3, tol = 0.01)
  expect_equal(ncol(fft2), ncol(fft_orig)*2/3, tol = 0.01)

})

test_that("Read binary audio", {
  out1 <- read_audio_bin(demo_audio)
  out2 <- read_audio_bin_old(demo_audio)
  expect_identical(out1, out2)

  out1 <- read_audio_bin(demo_audio, channels = 1)
  out2 <- read_audio_bin_old(demo_audio, channels = 1)
  expect_identical(out1, out2)

  out1_short <- read_audio_bin(demo_audio, start_time = 5)
  out2_short <- read_audio_bin_old(demo_audio, start_time = 5)
  expect_identical(out1_short, out2_short)
})

test_that("Write binary audio", {
  bin <- read_audio_bin(demo_audio)
  info <- av_media_info(demo_audio)
  channels <- info$audio$channels
  bitrate <- info$audio$bitrate
  output <- tempfile(fileext = '.mp3')
  write_audio_bin(bin, pcm_channels = channels, bit_rate = bitrate, output = output, verbose=FALSE)
  info2 <- av_media_info(output)
  unlink(output)
  expect_equal(info, info2, tolerance = 0.0001)
})
