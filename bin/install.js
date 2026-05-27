#!/usr/bin/env node

const fs = require('fs');
const path = require('path');

const SKILL_NAME = 'prod-mysql';
const SOURCE_DIR = path.join(__dirname, '..');

const skillDirs = [
  path.join(process.env.HOME || process.env.USERPROFILE, '.config', 'agents', 'skills'),
  path.join(process.env.HOME || process.env.USERPROFILE, '.kimi', 'skills'),
  path.join(process.env.HOME || process.env.USERPROFILE, '.claude', 'skills'),
];

function findOrCreateSkillDir() {
  for (const dir of skillDirs) {
    const parent = path.dirname(dir);
    if (fs.existsSync(parent)) {
      if (!fs.existsSync(dir)) {
        fs.mkdirSync(dir, { recursive: true });
      }
      return dir;
    }
  }
  const fallback = skillDirs[0];
  fs.mkdirSync(fallback, { recursive: true });
  return fallback;
}

function copyRecursive(src, dest) {
  const stat = fs.statSync(src);
  if (stat.isDirectory()) {
    if (!fs.existsSync(dest)) {
      fs.mkdirSync(dest, { recursive: true });
    }
    for (const entry of fs.readdirSync(src)) {
      copyRecursive(path.join(src, entry), path.join(dest, entry));
    }
  } else {
    fs.copyFileSync(src, dest);
  }
}

function install() {
  const targetDir = findOrCreateSkillDir();
  const skillDir = path.join(targetDir, SKILL_NAME);

  if (!fs.existsSync(skillDir)) {
    fs.mkdirSync(skillDir, { recursive: true });
  }

  // Copy SKILL.md
  const skillMdSrc = path.join(SOURCE_DIR, 'SKILL.md');
  const skillMdDest = path.join(skillDir, 'SKILL.md');
  if (!fs.existsSync(skillMdSrc)) {
    console.error('❌ Source SKILL.md not found:', skillMdSrc);
    process.exit(1);
  }
  fs.copyFileSync(skillMdSrc, skillMdDest);

  // Copy scripts/
  const scriptsSrc = path.join(SOURCE_DIR, 'scripts');
  const scriptsDest = path.join(skillDir, 'scripts');
  if (fs.existsSync(scriptsSrc)) {
    copyRecursive(scriptsSrc, scriptsDest);
  }

  console.log(`✅ Prod-mysql skill installed to: ${skillDir}`);
}

install();
