// The same glue as egl_glue.c, through Qt, as on the phone: Qt's platform
// plugin (wayland-egl on Sailfish, through libhybris) picks the EGL display
// and surfaces. Qt 5.6 only lets a context be made current on the thread
// that created it, and drape draws from its own threads, so each context is
// created on first use, on its own thread, sharing with a root context made
// here. Its offscreen surface must come from the GUI thread, so that is made
// in glue_ctx(). Kept out of drape's <GL/gl.h> world, like egl_glue.c.
// The Mali driver's TLS rule: libhybris's Android libraries use the first
// slots after TPIDR_EL0, where the executable's own TLS block starts, so it
// begins with 4 KiB of zeros (as in harbour-sailmaps/src/comaps/comapscore.cpp).
asm(".section .tdata.0sailmaps_guard,\"awT\",%progbits\n"
    ".balign 16\n"
    "sailmaps_tls_guard: .zero 4096\n"
    ".previous");

#include <QtGui/QOffscreenSurface>
#include <QtGui/QOpenGLContext>
#include <QtGui/QSurfaceFormat>
#include <GLES3/gl3.h>
#include <cstdio>
#include <cstdlib>

namespace {
QOpenGLContext * root = nullptr;
struct Ctx {
  QOffscreenSurface * surface = nullptr;
  QOpenGLContext * context = nullptr;
};
GLuint fbo, tex, rb;
int W, H;
}  // namespace

extern "C" {
int glue_init(void) {
  QSurfaceFormat f;
  f.setRenderableType(QSurfaceFormat::OpenGLES);
  f.setVersion(3, 1);
  f.setDepthBufferSize(24);
  f.setStencilBufferSize(8);
  root = new QOpenGLContext;
  root->setFormat(f);
  if (!root->create()) { std::fprintf(stderr, "GL: no root context\n"); return 0; }
  QSurfaceFormat got = root->format();
  std::fprintf(stderr, "GL: root context %d.%d %s\n", got.majorVersion(), got.minorVersion(),
               got.renderableType() == QSurfaceFormat::OpenGLES ? "ES" : "desktop");
  return 1;
}
void * glue_ctx(void *) {
  auto * c = new Ctx;
  c->surface = new QOffscreenSurface;
  c->surface->setFormat(root->format());
  c->surface->create();
  return c;
}
int glue_make_current(void * p) {
  auto * c = static_cast<Ctx *>(p);
  if (!c->context) {
    c->context = new QOpenGLContext;
    c->context->setFormat(root->format());
    c->context->setShareContext(root);
    if (!c->context->create()) { std::fprintf(stderr, "GL: context failed\n"); return 0; }
    if (!c->context->makeCurrent(c->surface)) return 0;
    std::fprintf(stderr, "GL: %s | %s | %s\n", glGetString(GL_VENDOR), glGetString(GL_RENDERER),
                 glGetString(GL_VERSION));
    return 1;
  }
  return c->context->makeCurrent(c->surface);
}
void glue_done(void) {
  if (QOpenGLContext * c = QOpenGLContext::currentContext()) c->doneCurrent();
}
void glue_fbo(int w, int h) {
  W = w; H = h;
  if (!fbo) { glGenFramebuffers(1, &fbo); glGenTextures(1, &tex); glGenRenderbuffers(1, &rb); }
  glBindTexture(GL_TEXTURE_2D, tex);
  glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, w, h, 0, GL_RGBA, GL_UNSIGNED_BYTE, nullptr);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
  glBindRenderbuffer(GL_RENDERBUFFER, rb);
  glRenderbufferStorage(GL_RENDERBUFFER, GL_DEPTH24_STENCIL8, w, h);
  glBindFramebuffer(GL_FRAMEBUFFER, fbo);
  glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, tex, 0);
  glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_STENCIL_ATTACHMENT, GL_RENDERBUFFER, rb);
  std::fprintf(stderr, "FBO %dx%d status %x\n", w, h, glCheckFramebufferStatus(GL_FRAMEBUFFER));
}
void glue_bind_fbo(void) { glBindFramebuffer(GL_FRAMEBUFFER, fbo); }
unsigned char * glue_read(int * w, int * h) {
  glBindFramebuffer(GL_FRAMEBUFFER, fbo);
  auto * p = static_cast<unsigned char *>(std::malloc(static_cast<size_t>(W) * H * 4));
  glReadPixels(0, 0, W, H, GL_RGBA, GL_UNSIGNED_BYTE, p);
  *w = W; *h = H;
  return p;
}
}
