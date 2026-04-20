#!/bin/bash
set -e  # Exit on any error

echo "=========================================="
echo "Android APK Build Setup for EC2"
echo "=========================================="

# Update system
echo "Step 1: Updating system packages..."
sudo yum update -y || sudo apt-get update -y

# Install required packages
echo "Step 2: Installing required packages..."
if command -v yum &> /dev/null; then
    # Amazon Linux / RHEL
    sudo yum install -y wget unzip tar gzip
    sudo yum install -y java-17-amazon-corretto-devel || sudo yum install -y java-17-openjdk-devel
else
    # Ubuntu / Debian
    sudo apt-get install -y wget unzip tar gzip
    sudo apt-get install -y openjdk-17-jdk
fi

# Verify Java installation
echo "Step 3: Verifying Java installation..."
java -version
echo "JAVA_HOME: ${JAVA_HOME:-Not set, will set it}"

# Set JAVA_HOME if not already set
if [ -z "$JAVA_HOME" ]; then
    if [ -d "/usr/lib/jvm/java-17-amazon-corretto" ]; then
        export JAVA_HOME="/usr/lib/jvm/java-17-amazon-corretto"
    elif [ -d "/usr/lib/jvm/java-17-openjdk-amd64" ]; then
        export JAVA_HOME="/usr/lib/jvm/java-17-openjdk-amd64"
    elif [ -d "/usr/lib/jvm/java-17-openjdk" ]; then
        export JAVA_HOME="/usr/lib/jvm/java-17-openjdk"
    else
        export JAVA_HOME=$(dirname $(dirname $(readlink -f $(which java))))
    fi
    echo "JAVA_HOME set to: $JAVA_HOME"
fi

# Create Android SDK directory
echo "Step 4: Setting up Android SDK..."
ANDROID_SDK_ROOT="$HOME/android-sdk"
mkdir -p "$ANDROID_SDK_ROOT"
cd "$ANDROID_SDK_ROOT"

# Download Android Command Line Tools
echo "Step 5: Downloading Android Command Line Tools..."
CMDLINE_TOOLS_URL="https://dl.google.com/android/repository/commandlinetools-linux-11076708_latest.zip"
wget -q "$CMDLINE_TOOLS_URL" -O cmdline-tools.zip
unzip -q cmdline-tools.zip
mkdir -p cmdline-tools/latest
mv cmdline-tools/* cmdline-tools/latest/ 2>/dev/null || true
rm cmdline-tools.zip

# Set up environment variables
echo "Step 6: Setting up environment variables..."
export ANDROID_HOME="$ANDROID_SDK_ROOT"
export ANDROID_SDK_ROOT="$ANDROID_SDK_ROOT"
export PATH="$ANDROID_SDK_ROOT/cmdline-tools/latest/bin:$ANDROID_SDK_ROOT/platform-tools:$ANDROID_SDK_ROOT/build-tools/34.0.0:$PATH"

# Add to bash profile for persistence
cat >> ~/.bashrc << 'EOF'

# Android SDK
export ANDROID_HOME="$HOME/android-sdk"
export ANDROID_SDK_ROOT="$HOME/android-sdk"
export PATH="$ANDROID_SDK_ROOT/cmdline-tools/latest/bin:$ANDROID_SDK_ROOT/platform-tools:$ANDROID_SDK_ROOT/build-tools/34.0.0:$PATH"
EOF

echo "Environment variables added to ~/.bashrc"

# Accept licenses first
echo "Step 7: Accepting Android SDK licenses..."
yes | sdkmanager --licenses || true

# Install required Android SDK components
echo "Step 8: Installing Android SDK components (this may take a few minutes)..."
sdkmanager --install "platform-tools"
sdkmanager --install "platforms;android-34"
sdkmanager --install "build-tools;34.0.0"
sdkmanager --install "cmdline-tools;latest"

echo "Step 9: Verifying SDK installation..."
sdkmanager --list_installed

# Navigate to project directory
echo "Step 10: Preparing project for build..."
PROJECT_DIR="$HOME/kotlin-hello-world"

# Check if we're already in the project directory
if [ -f "gradlew" ]; then
    PROJECT_DIR=$(pwd)
    echo "Using current directory: $PROJECT_DIR"
elif [ -d "$HOME/kotlin-hello-world" ]; then
    cd "$HOME/kotlin-hello-world"
    PROJECT_DIR="$HOME/kotlin-hello-world"
    echo "Using project directory: $PROJECT_DIR"
else
    echo "ERROR: Project directory not found!"
    echo "Please ensure the project is uploaded to: $HOME/kotlin-hello-world"
    echo "Or run this script from the project root directory."
    exit 1
fi

# Make gradlew executable
chmod +x gradlew

# Download Gradle wrapper JAR if missing
if [ ! -f "gradle/wrapper/gradle-wrapper.jar" ]; then
    echo "Step 10.5: Downloading Gradle wrapper JAR..."
    mkdir -p gradle/wrapper
    wget -q https://raw.githubusercontent.com/gradle/gradle/v8.2.0/gradle/wrapper/gradle-wrapper.jar -O gradle/wrapper/gradle-wrapper.jar
    echo "Gradle wrapper JAR downloaded successfully"
fi

# Create local.properties with SDK path
echo "Step 11: Creating local.properties..."
echo "sdk.dir=$ANDROID_SDK_ROOT" > local.properties

# Clean and build the APK
echo "Step 12: Building APK (this may take several minutes on first run)..."
./gradlew clean
./gradlew assembleDebug --stacktrace

# Find and display the APK location
echo ""
echo "=========================================="
echo "BUILD SUCCESSFUL!"
echo "=========================================="
APK_PATH=$(find app/build/outputs/apk -name "*.apk" -type f | head -n 1)
if [ -n "$APK_PATH" ]; then
    APK_SIZE=$(du -h "$APK_PATH" | cut -f1)
    echo "APK Location: $APK_PATH"
    echo "APK Size: $APK_SIZE"
    echo ""
    echo "To download the APK from EC2, run on your local machine:"
    echo "scp -i your-key.pem ec2-user@your-ec2-ip:$PROJECT_DIR/$APK_PATH ."
else
    echo "WARNING: APK file not found. Check the build output above for errors."
    exit 1
fi

echo ""
echo "=========================================="
echo "Setup Complete!"
echo "=========================================="
echo "Environment variables have been added to ~/.bashrc"
echo "Run 'source ~/.bashrc' or log out and back in to use them in future sessions."
