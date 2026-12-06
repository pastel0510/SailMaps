// Plain EGL/GLES glue, kept out of drape's <GL/gl.h> world.
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES3/gl3.h>
#include <stdio.h>
#include <stdlib.h>
static EGLDisplay dpy;
static EGLConfig cfg;
int glue_init(void) {
  PFNEGLGETPLATFORMDISPLAYEXTPROC gpd = (PFNEGLGETPLATFORMDISPLAYEXTPROC)eglGetProcAddress("eglGetPlatformDisplayEXT");
  dpy = gpd ? gpd(EGL_PLATFORM_SURFACELESS_MESA, EGL_DEFAULT_DISPLAY, NULL) : eglGetDisplay(EGL_DEFAULT_DISPLAY);
  if (!eglInitialize(dpy, NULL, NULL)) return 0;
  eglBindAPI(EGL_OPENGL_ES_API);
  EGLint a[] = {EGL_RENDERABLE_TYPE, EGL_OPENGL_ES3_BIT, EGL_SURFACE_TYPE, EGL_PBUFFER_BIT, EGL_NONE};
  EGLint n = 0;
  if (!eglChooseConfig(dpy, a, &cfg, 1, &n) || n < 1) { EGLint b[] = {EGL_RENDERABLE_TYPE, EGL_OPENGL_ES3_BIT, EGL_NONE}; eglChooseConfig(dpy, b, &cfg, 1, &n); }
  fprintf(stderr, "EGL: %s configs=%d\n", eglQueryString(dpy, EGL_VERSION), n);
  return n > 0;
}
void * glue_ctx(void * share) {
  EGLint a[] = {EGL_CONTEXT_MAJOR_VERSION, 3, EGL_CONTEXT_MINOR_VERSION, 1, EGL_NONE};
  return eglCreateContext(dpy, cfg, share ? (EGLContext)share : EGL_NO_CONTEXT, a);
}
int glue_make_current(void * c) { return eglMakeCurrent(dpy, EGL_NO_SURFACE, EGL_NO_SURFACE, (EGLContext)c); }
void glue_done(void) { eglMakeCurrent(dpy, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT); }
static GLuint fbo, tex, rb; static int W, H;
void glue_fbo(int w, int h) {
  W = w; H = h;
  if (!fbo) { glGenFramebuffers(1, &fbo); glGenTextures(1, &tex); glGenRenderbuffers(1, &rb); }
  glBindTexture(GL_TEXTURE_2D, tex);
  glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, w, h, 0, GL_RGBA, GL_UNSIGNED_BYTE, NULL);
  glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
  glBindRenderbuffer(GL_RENDERBUFFER, rb);
  glRenderbufferStorage(GL_RENDERBUFFER, GL_DEPTH24_STENCIL8, w, h);
  glBindFramebuffer(GL_FRAMEBUFFER, fbo);
  glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, tex, 0);
  glFramebufferRenderbuffer(GL_FRAMEBUFFER, GL_DEPTH_STENCIL_ATTACHMENT, GL_RENDERBUFFER, rb);
  fprintf(stderr, "FBO %dx%d status %x\n", w, h, glCheckFramebufferStatus(GL_FRAMEBUFFER));
}
void glue_bind_fbo(void) { glBindFramebuffer(GL_FRAMEBUFFER, fbo); }
unsigned char * glue_read(int * w, int * h) {
  glBindFramebuffer(GL_FRAMEBUFFER, fbo);
  unsigned char * p = malloc((size_t)W * H * 4);
  glReadPixels(0, 0, W, H, GL_RGBA, GL_UNSIGNED_BYTE, p);
  *w = W; *h = H; return p;
}
const char * glue_renderer(void) { return (const char *)glGetString(GL_RENDERER); }
