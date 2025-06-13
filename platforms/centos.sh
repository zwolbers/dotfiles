#! /usr/bin/env bash

echo "You need to proofread this script.  Comment out parts as necessary."
exit 1


# Let's begin...
set -ex


# Basic setup
sudo yum -y install \
    make \
    stow \
    tmux \
    neovim \
    tldr

mkdir ~/.old/
mv \
    ~/.bashrc \
    ~/.bash_profile \
    ~/.old/

cd ~/Projects/dotfiles/
make home nvim tmux


# Setup GUI (if needed)
exit 0
sudo yum -y install \
    openbox \
    xfce4-cpugraph-plugin \
    xfce4-systemload-plugin \
    xfce4-diskperf-plugin \
    xfce4-netload-plugin \
    xfce4-clipman-plugin \
    xfce4-notifyd

sudo yum -y group install \
    xfce


# Should be able to use GDM (or whatever) to switch sessions.
exit 0


# If using Xvnc...
cat << EOF > ~/startwm.sh
#! /bin/bash
startxfce4
EOF
chmod +x ~/startwm.sh

