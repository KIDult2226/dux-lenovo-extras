// Y900 front-camera face presence probe for the Lenovo extras attention feature.
// This is a Linux-only approximation (OpenCV YuNet face detector); it is not
// the stock AON/Tobii eye-gaze pipeline.
#include <gst/gst.h>
#include <gst/app/gstappsink.h>
#include <gst/video/video.h>
#include <opencv2/opencv.hpp>

#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <string>

static const char *kDefaultCamera =
    "/base/soc@0/cci@ac7b000/i2c-bus@1/camera-sensor@36";
static const char *kDefaultModel =
    "/usr/local/share/tb522fu/face_detection_yunet_2023mar.onnx";

static int detect_image(const cv::Mat &bgr, cv::Ptr<cv::FaceDetectorYN> &detector,
                        bool debug)
{
    detector->setInputSize(bgr.size());
    cv::Mat faces;
    detector->detect(bgr, faces);
    if (debug) {
        std::fprintf(stderr, "frame=%dx%d faces=%d\n",
                     bgr.cols, bgr.rows, faces.rows);
        for (int i = 0; i < faces.rows; i++) {
            const float *f = faces.ptr<float>(i);
            std::fprintf(stderr, "  face x=%.0f y=%.0f w=%.0f h=%.0f score=%.3f\n",
                         f[0], f[1], f[2], f[3], f[14]);
        }
    }
    return faces.rows > 0 ? 0 : 1;
}

int main(int argc, char **argv)
{
    std::string camera = kDefaultCamera;
    std::string model_path = kDefaultModel;
    std::string image_path;
    int timeout_ms = 2600;
    int max_frames = 6;
    bool debug = false;

    for (int i = 1; i < argc; ++i) {
        std::string a = argv[i];
        if (a == "--debug") {
            debug = true;
        } else if (a == "--camera" && i + 1 < argc) {
            camera = argv[++i];
        } else if (a == "--model" && i + 1 < argc) {
            model_path = argv[++i];
        } else if (a == "--image" && i + 1 < argc) {
            image_path = argv[++i];
        } else if (a == "--timeout-ms" && i + 1 < argc) {
            timeout_ms = std::atoi(argv[++i]);
        } else if (a == "--frames" && i + 1 < argc) {
            max_frames = std::atoi(argv[++i]);
        } else {
            std::fprintf(stderr, "usage: %s [--camera NAME] [--model ONNX] [--image FILE] [--timeout-ms N] [--frames N] [--debug]\n", argv[0]);
            return 2;
        }
    }

    cv::Ptr<cv::FaceDetectorYN> detector;
    try {
        detector = cv::FaceDetectorYN::create(model_path, "", cv::Size(320, 320),
                                               0.6f, 0.3f, 5000);
    } catch (const cv::Exception &e) {
        std::fprintf(stderr, "cannot load YuNet model %s: %s\n",
                     model_path.c_str(), e.what());
        return 2;
    }
    if (!detector) {
        std::fprintf(stderr, "cannot create YuNet detector from %s\n",
                     model_path.c_str());
        return 2;
    }

    if (!image_path.empty()) {
        cv::Mat img = cv::imread(image_path, cv::IMREAD_COLOR);
        if (img.empty()) {
            std::fprintf(stderr, "cannot read image %s\n", image_path.c_str());
            return 2;
        }
        return detect_image(img, detector, debug);
    }

    gst_init(nullptr, nullptr);
    std::string desc =
        "libcamerasrc camera-name=\"" + camera + "\" ! "
        "video/x-raw,pixel-aspect-ratio=1/1 ! videoconvert ! videoscale ! "
        "video/x-raw,format=BGR,width=640,height=480 ! appsink name=face_sink "
        "max-buffers=1 drop=true sync=false";
    GError *err = nullptr;
    GstElement *pipeline = gst_parse_launch(desc.c_str(), &err);
    if (!pipeline || err) {
        std::fprintf(stderr, "pipeline parse error: %s\n",
                     err ? err->message : "unknown");
        if (err)
            g_error_free(err);
        if (pipeline)
            gst_object_unref(pipeline);
        return 2;
    }
    GstElement *sink_elem = gst_bin_get_by_name(GST_BIN(pipeline), "face_sink");
    if (!sink_elem || !GST_IS_APP_SINK(sink_elem)) {
        std::fprintf(stderr, "appsink missing\n");
        if (sink_elem)
            gst_object_unref(sink_elem);
        gst_object_unref(pipeline);
        return 2;
    }
    GstAppSink *sink = GST_APP_SINK(sink_elem);
    GstCaps *sink_caps = gst_caps_from_string("video/x-raw,format=BGR");
    gst_app_sink_set_caps(sink, sink_caps);
    gst_caps_unref(sink_caps);
    gst_app_sink_set_drop(sink, TRUE);
    gst_app_sink_set_max_buffers(sink, 1);

    GstStateChangeReturn sr =
        gst_element_set_state(pipeline, GST_STATE_PLAYING);
    int rc = 2;
    if (sr == GST_STATE_CHANGE_FAILURE) {
        std::fprintf(stderr, "camera pipeline failed to start\n");
        goto out;
    }

    {
        auto deadline = std::chrono::steady_clock::now() +
                        std::chrono::milliseconds(timeout_ms);
        int frames = 0;
        while (frames < max_frames) {
            auto now = std::chrono::steady_clock::now();
            if (now >= deadline)
                break;
            auto remain = std::chrono::duration_cast<std::chrono::milliseconds>(
                              deadline - now).count();
            GstSample *sample = gst_app_sink_try_pull_sample(
                sink, static_cast<GstClockTime>(std::max<long long>(remain, 1)) * GST_MSECOND);
            if (!sample)
                break;
            GstCaps *caps = gst_sample_get_caps(sample);
            GstBuffer *buf = gst_sample_get_buffer(sample);
            GstVideoInfo info;
            if (!caps || !buf || !gst_video_info_from_caps(&info, caps)) {
                gst_sample_unref(sample);
                continue;
            }
            GstMapInfo map;
            if (gst_buffer_map(buf, &map, GST_MAP_READ)) {
                frames++;
                cv::Mat view(GST_VIDEO_INFO_HEIGHT(&info),
                             GST_VIDEO_INFO_WIDTH(&info), CV_8UC3,
                             map.data,
                             GST_VIDEO_INFO_PLANE_STRIDE(&info, 0));
                cv::Mat copy = view.clone();
                gst_buffer_unmap(buf, &map);
                gst_sample_unref(sample);
                if (detect_image(copy, detector, debug) == 0) {
                    rc = 0;
                    break;
                }
            } else {
                gst_sample_unref(sample);
            }
        }
        if (frames == 0) {
            std::fprintf(stderr, "no camera frames received\n");
            rc = 2;
        } else if (rc != 0) {
            rc = 1;
        }
    }

out:
    gst_element_set_state(pipeline, GST_STATE_NULL);
    gst_object_unref(sink_elem);
    gst_object_unref(pipeline);
    return rc;
}
