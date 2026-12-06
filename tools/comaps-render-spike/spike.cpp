// Milestone-1 spike: drape_frontend without Framework, headless EGL, PNG out.
#include "drape_frontend/drape_engine.hpp"
#include "drape_frontend/map_data_provider.hpp"
#include "drape/oglcontext.hpp"
#include "drape/graphics_context_factory.hpp"
#include "indexer/classificator_loader.hpp"
#include "indexer/data_source.hpp"
#include "indexer/map_style_reader.hpp"
#include "indexer/feature_source.hpp"
#include "platform/local_country_file.hpp"
#include "platform/platform.hpp"
#include "geometry/mercator.hpp"
#include "base/logging.hpp"
#include <QtGui/QGuiApplication>
#include <QtCore/QTimer>
#include <QtGui/QImage>
#include <atomic>
#include <cstdlib>

extern "C" {
int glue_init(void); void * glue_ctx(void *); int glue_make_current(void *); void glue_done(void);
void glue_fbo(int, int); void glue_bind_fbo(void); unsigned char * glue_read(int *, int *);
}

static std::atomic<int> g_frames{0};
static std::atomic<bool> g_save{false};
static std::string g_out = "out.png";

class DrawCtx : public dp::OGLContext {
public:
  explicit DrawCtx(void * share) : m_ctx(glue_ctx(share)) { CHECK(m_ctx, ()); }
  void * Native() const { return m_ctx; }
  void MakeCurrent() override { CHECK(glue_make_current(m_ctx), ()); }
  void DoneCurrent() override { glue_done(); }
  void Resize(uint32_t w, uint32_t h) override { glue_fbo(w, h); }
  void SetFramebuffer(ref_ptr<dp::BaseFramebuffer> fb) override { if (fb) fb->Bind(); else glue_bind_fbo(); }
  void Present() override {
    ++g_frames;
    if (g_save.exchange(false)) {
      int w, h; unsigned char * p = glue_read(&w, &h);
      QImage img(p, w, h, QImage::Format_RGBA8888);
      img.mirrored().save(QString::fromStdString(g_out));
      free(p);
      LOG(LINFO, ("saved", g_out, w, h));
    }
  }
private:
  void * m_ctx;
};

class UploadCtx : public dp::OGLContext {
public:
  explicit UploadCtx(void * share) : m_ctx(glue_ctx(share)) { CHECK(m_ctx, ()); }
  void MakeCurrent() override { CHECK(glue_make_current(m_ctx), ()); }
  void DoneCurrent() override { glue_done(); }
  void Present() override {}
  void SetFramebuffer(ref_ptr<dp::BaseFramebuffer>) override {}
private:
  void * m_ctx;
};

class Factory : public dp::GraphicsContextFactory {
public:
  Factory() { m_draw = std::make_unique<DrawCtx>(nullptr); m_upload = std::make_unique<UploadCtx>(m_draw->Native()); }
  dp::GraphicsContext * GetDrawContext() override { return m_draw.get(); }
  dp::GraphicsContext * GetResourcesUploadContext() override { return m_upload.get(); }
  bool IsDrawContextCreated() const override { return true; }
  bool IsUploadContextCreated() const override { return true; }
private:
  std::unique_ptr<DrawCtx> m_draw; std::unique_ptr<UploadCtx> m_upload;
};

int main(int argc, char ** argv) {
  // argv: mwm dir, lat, lon, zoom, out.png, style
  // A GUI application: qt_glue.cpp needs a platform plugin (and egl_glue.c
  // does not mind one).
  QGuiApplication app(argc, argv);
  CHECK(argc >= 6, ("usage: spike LAT LON ZOOM OUT.png STYLE(int)"));
  double lat = atof(argv[1]), lon = atof(argv[2]); int zoom = atoi(argv[3]); g_out = argv[4];
  GetStyleReader().SetCurrentStyle(static_cast<MapStyle>(atoi(argv[5])));
  classificator::Load();
  FrozenDataSource ds;
  auto & pl = GetPlatform();
  Platform::FilesList files; pl.GetFilesByExt(pl.WritableDir(), DATA_FILE_EXTENSION, files);
  for (auto const & f : files) {
    platform::LocalCountryFile lf(pl.WritableDir(), platform::CountryFile(f.substr(0, f.size() - 4)), 0);
    lf.SyncWithDisk();
    auto r = ds.RegisterMap(lf);
    LOG(LINFO, ("registered", f, r.second));
  }
  CHECK(glue_init(), ());
  Factory factory;
  df::MapDataProvider model(
      [&ds](df::MapDataProvider::TReadCallback<FeatureID const> const & fn, m2::RectD const & r, int scale)
      { ds.ForEachFeatureIDInRect(fn, r, scale, covering::LowLevelsOnly); },
      [&ds](df::MapDataProvider::TReadCallback<FeatureType> const & fn, std::vector<FeatureID> const & ids)
      { ds.ReadFeatures(fn, ids); },
      [](std::string_view) { return true; }, [](m2::PointD const &, int) {});
  int const W = 1080, H = 1080; double const vs = 2.0;
  df::DrapeEngine::Params p(dp::ApiVersion::OpenGLES3, make_ref(&factory), dp::Viewport(0, 0, W, H), model,
      df::Hints{}, vs, 1.0, gui::TWidgetsInitInfo{}, [](location::EMyPositionMode, bool) {},
      false, false, false, false, false, {}, false, false, false, std::nullopt,
      [](std::list<df::OverlayShowEvent> &&) {}, [] { LOG(LINFO, ("graphics context initialized")); }, {});
  auto engine = std::make_unique<df::DrapeEngine>(std::move(p));
  engine->Resize(W, H);
  engine->SetModelViewCenter(mercator::FromLatLon(lat, lon), zoom, false, false);
  QTimer::singleShot(8000, [] { g_save = true; });
  QTimer::singleShot(10000, [&] { LOG(LINFO, ("frames", g_frames.load())); engine.reset(); app.quit(); });
  return app.exec();
}
