/* FocusLock AI — product site interactions. No dependencies, no network. */
(() => {
  'use strict';

  const header = document.getElementById('site-header');
  const toggle = document.querySelector('.nav-toggle');
  const nav = document.getElementById('site-nav');

  /* Mobile navigation */
  if (toggle && nav) {
    const iconUse = toggle.querySelector('use');
    const setNav = (open) => {
      nav.classList.toggle('is-open', open);
      toggle.setAttribute('aria-expanded', String(open));
      if (iconUse) iconUse.setAttribute('href', open ? '#i-close' : '#i-menu');
      toggle.querySelector('.sr-only').textContent = open ? 'Close navigation' : 'Open navigation';
    };

    toggle.addEventListener('click', () => {
      setNav(!nav.classList.contains('is-open'));
    });

    nav.addEventListener('click', (event) => {
      if (event.target.closest('a')) setNav(false);
    });

    document.addEventListener('keydown', (event) => {
      if (event.key === 'Escape' && nav.classList.contains('is-open')) {
        setNav(false);
        toggle.focus();
      }
    });

    document.addEventListener('click', (event) => {
      if (nav.classList.contains('is-open') && !event.target.closest('.nav-inner')) setNav(false);
    });

    window.addEventListener('resize', () => {
      if (window.innerWidth > 960) setNav(false);
    });
  }

  /* Header elevation after scrolling */
  if (header) {
    const onScroll = () => header.classList.toggle('is-scrolled', window.scrollY > 8);
    onScroll();
    window.addEventListener('scroll', onScroll, { passive: true });
  }

  /* Reveal sections as they enter the viewport */
  const reveals = document.querySelectorAll('.reveal');
  const reduceMotion = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  if (reveals.length) {
    if (reduceMotion || !('IntersectionObserver' in window)) {
      reveals.forEach((el) => el.classList.add('is-visible'));
    } else {
      const observer = new IntersectionObserver((entries) => {
        entries.forEach((entry) => {
          if (entry.isIntersecting) {
            entry.target.classList.add('is-visible');
            observer.unobserve(entry.target);
          }
        });
      }, { rootMargin: '0px 0px -8% 0px', threshold: 0.06 });
      reveals.forEach((el) => observer.observe(el));
    }
  }

  /* Copy the clone command */
  const copyButton = document.querySelector('[data-copy-target]');
  if (copyButton) {
    const label = copyButton.querySelector('span');
    const iconUse = copyButton.querySelector('use');
    let resetTimer;

    const copyText = async (text) => {
      if (navigator.clipboard && window.isSecureContext) {
        await navigator.clipboard.writeText(text);
        return;
      }
      const helper = document.createElement('textarea');
      helper.value = text;
      helper.setAttribute('readonly', '');
      helper.style.position = 'fixed';
      helper.style.opacity = '0';
      document.body.appendChild(helper);
      helper.select();
      const copied = document.execCommand('copy');
      helper.remove();
      if (!copied) throw new Error('Copy failed');
    };

    copyButton.addEventListener('click', async () => {
      const target = document.getElementById(copyButton.dataset.copyTarget);
      if (!target) return;
      try {
        await copyText(target.innerText.trim());
        label.textContent = 'Copied';
        if (iconUse) iconUse.setAttribute('href', '#i-check');
      } catch {
        label.textContent = 'Select & copy';
        if (iconUse) iconUse.setAttribute('href', '#i-copy');
      }
      copyButton.classList.add('is-copied');
      clearTimeout(resetTimer);
      resetTimer = setTimeout(() => {
        label.textContent = 'Copy';
        if (iconUse) iconUse.setAttribute('href', '#i-copy');
        copyButton.classList.remove('is-copied');
      }, 1800);
    });
  }

  /* Footer year */
  const year = document.getElementById('year');
  if (year) year.textContent = String(new Date().getFullYear());
})();
