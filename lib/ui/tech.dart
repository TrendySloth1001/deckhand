import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'monogram.dart';

/// What apps are made with, by the name of its picture in assets/tech.
const techNames = {
  'nodejs': 'Node.js',
  'nextjs': 'Next.js',
  'nuxtjs': 'Nuxt',
  'angular': 'Angular',
  'svelte': 'SvelteKit',
  'astro': 'Astro',
  'wordpress': 'WordPress',
  'php': 'PHP',
  'laravel': 'Laravel',
  'django': 'Django',
  'fastapi': 'FastAPI',
  'python': 'Python',
  'flask': 'Flask',
  'dotnetcore': '.NET',
  'docker': 'Docker',
  'nginx': 'nginx',
};

/// The logo of a technology in [techNames].
class TechLogo extends StatelessWidget {
  const TechLogo(this.tech, {super.key, this.size = 32});
  final String tech;
  final double size;

  @override
  Widget build(BuildContext context) => LogoTile(
    size: size,
    color: Colors.white,
    child: SvgPicture.asset('assets/tech/$tech.svg', width: size * 0.7, height: size * 0.7),
  );
}
