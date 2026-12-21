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

  /* Hero glow follows the pointer with a soft lag — decorative, fine pointers only */
  const hero = document.querySelector('.hero');
  const heroGlow = hero ? hero.querySelector('.hero-glow') : null;
  const finePointer = window.matchMedia('(hover: hover) and (pointer: fine)').matches;
  const prefersReduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  if (hero && heroGlow && finePointer && !prefersReduced) {
    let targetX = 0;
    let targetY = 0;
    let currentX = 0;
    let currentY = 0;
    let frame = 0;

    const step = () => {
      frame = 0;
      currentX += (targetX - currentX) * 0.075;
      currentY += (targetY - currentY) * 0.075;
      heroGlow.style.transform = `translate3d(${currentX.toFixed(2)}px, ${currentY.toFixed(2)}px, 0)`;
      if (Math.abs(targetX - currentX) > 0.15 || Math.abs(targetY - currentY) > 0.15) {
        frame = requestAnimationFrame(step);
      }
    };
    const queue = () => {
      if (!frame) frame = requestAnimationFrame(step);
    };

    hero.addEventListener('pointermove', (event) => {
      const rect = hero.getBoundingClientRect();
      targetX = ((event.clientX - rect.left) / rect.width - 0.5) * 72;
      targetY = ((event.clientY - rect.top) / rect.height - 0.5) * 44;
      queue();
    }, { passive: true });

    hero.addEventListener('pointerleave', () => {
      targetX = 0;
      targetY = 0;
      queue();
    });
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

  /* FAQ: keep one answer open at a time */
  const faqItems = Array.from(document.querySelectorAll('.faq-item'));
  faqItems.forEach((item) => {
    item.addEventListener('toggle', () => {
      if (!item.open) return;
      faqItems.forEach((other) => {
        if (other !== item && other.open) other.open = false;
      });
    });
  });

  /* Footer year */
  const year = document.getElementById('year');
  if (year) year.textContent = String(new Date().getFullYear());
})();
