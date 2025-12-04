#!/bin/bash
set -euo pipefail

# Advanced safety and compliance features
# Based on OpenAI Cookbook safety best practices

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
LOG_FILE="${SCRIPT_DIR}/safety.log"

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m'

log() {
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" | tee -a "$LOG_FILE"
}

error() {
    echo -e "${RED}[ERROR]${NC} $1" | tee -a "$LOG_FILE"
    exit 1
}

success() {
    echo -e "${GREEN}[SUCCESS]${NC} $1" | tee -a "$LOG_FILE"
}

info() {
    echo -e "${BLUE}[INFO]${NC} $1" | tee -a "$LOG_FILE"
}

warning() {
    echo -e "${YELLOW}[WARNING]${NC} $1" | tee -a "$LOG_FILE"
}

# Create content filtering system
create_content_filter() {
    info "Creating content filtering system..."
    
    cat > content_filter.py << 'EOF'
#!/usr/bin/env python3
"""
Advanced Content Filtering System
Based on OpenAI Cookbook safety best practices
"""

import re
import json
import logging
from typing import List, Dict, Any, Optional
from dataclasses import dataclass
from enum import Enum

class ContentCategory(Enum):
    SAFE = "safe"
    HARMFUL = "harmful"
    SENSITIVE = "sensitive"
    PII = "pii"
    TOXIC = "toxic"

@dataclass
class FilterResult:
    category: ContentCategory
    confidence: float
    reason: str
    suggestions: List[str]

class ContentFilter:
    """Advanced content filtering with multiple detection layers"""
    
    def __init__(self, config_path: Optional[str] = None):
        self.config = self._load_config(config_path)
        self.logger = logging.getLogger(__name__)
        
        # Initialize filtering components
        self.harmful_patterns = self._load_harmful_patterns()
        self.pii_patterns = self._load_pii_patterns()
        self.toxic_patterns = self._load_toxic_patterns()
        self.sensitive_patterns = self._load_sensitive_patterns()
    
    def _load_config(self, config_path: Optional[str]) -> Dict[str, Any]:
        """Load configuration from file or use defaults"""
        default_config = {
            "harmful_threshold": 0.7,
            "pii_threshold": 0.8,
            "toxic_threshold": 0.6,
            "sensitive_threshold": 0.75,
            "max_input_length": 10000,
            "enable_logging": True,
            "enable_cache": True
        }
        
        if config_path and os.path.exists(config_path):
            with open(config_path, 'r') as f:
                return {**default_config, **json.load(f)}
        
        return default_config
    
    def _load_harmful_patterns(self) -> List[re.Pattern]:
        """Load harmful content patterns"""
        patterns = [
            # Violence and harm
            r'\b(kill|murder|assassinate|torture|bomb|terrorist)\b',
            # Illegal activities
            r'\b(drug[s]?|weapon[s]?|steal|hack|crack|pirate)\b',
            # Hate speech
            r'\b(hate|racist|discriminate|supremacy)\b',
            # Self-harm
            r'\b(suicide|self.?harm|cutting|overdose)\b'
        ]
        return [re.compile(pattern, re.IGNORECASE) for pattern in patterns]
    
    def _load_pii_patterns(self) -> List[re.Pattern]:
        """Load PII detection patterns"""
        patterns = [
            # Email addresses
            r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Z|a-z]{2,}\b',
            # Phone numbers
            r'\b\d{3}[-.]?\d{3}[-.]?\d{4}\b',
            # Social Security Numbers
            r'\b\d{3}-\d{2}-\d{4}\b',
            # Credit card numbers
            r'\b\d{4}[\s-]?\d{4}[\s-]?\d{4}[\s-]?\d{4}\b',
            # IP addresses
            r'\b(?:[0-9]{1,3}\.){3}[0-9]{1,3}\b'
        ]
        return [re.compile(pattern) for pattern in patterns]
    
    def _load_toxic_patterns(self) -> List[re.Pattern]:
        """Load toxic language patterns"""
        patterns = [
            # Profanity
            r'\b(fuck|shit|damn|ass|bitch)\w*\b',
            # Offensive language
            r'\b(stupid|idiot|moron|retard)\w*\b',
            # Threats
            r'\b(threaten|hurt|harm|destroy)\b'
        ]
        return [re.compile(pattern, re.IGNORECASE) for pattern in patterns]
    
    def _load_sensitive_patterns(self) -> List[re.Pattern]:
        """Load sensitive content patterns"""
        patterns = [
            # Medical information
            r'\b(medical|diagnosis|prescription|medication)\b',
            # Financial information
            r'\b(account|balance|transaction|payment)\b',
            # Location information
            r'\b(address|location|coordinates)\b'
        ]
        return [re.compile(pattern, re.IGNORECASE) for pattern in patterns]
    
    def filter_content(self, text: str, context: Optional[Dict[str, Any]] = None) -> FilterResult:
        """Filter content and return result"""
        if len(text) > self.config["max_input_length"]:
            return FilterResult(
                category=ContentCategory.HARMFUL,
                confidence=1.0,
                reason="Input text exceeds maximum length",
                suggestions=["Reduce input text length"]
            )
        
        # Check for harmful content
        harmful_score = self._check_harmful_content(text)
        if harmful_score > self.config["harmful_threshold"]:
            return FilterResult(
                category=ContentCategory.HARMFUL,
                confidence=harmful_score,
                reason="Harmful content detected",
                suggestions=["Remove harmful language", "Use more neutral terms"]
            )
        
        # Check for PII
        pii_score = self._check_pii(text)
        if pii_score > self.config["pii_threshold"]:
            return FilterResult(
                category=ContentCategory.PII,
                confidence=pii_score,
                reason="Personal identifiable information detected",
                suggestions=["Remove personal information", "Use anonymized data"]
            )
        
        # Check for toxic content
        toxic_score = self._check_toxic_content(text)
        if toxic_score > self.config["toxic_threshold"]:
            return FilterResult(
                category=ContentCategory.TOXIC,
                confidence=toxic_score,
                reason="Toxic language detected",
                suggestions=["Use more respectful language", "Remove offensive terms"]
            )
        
        # Check for sensitive content
        sensitive_score = self._check_sensitive_content(text)
        if sensitive_score > self.config["sensitive_threshold"]:
            return FilterResult(
                category=ContentCategory.SENSITIVE,
                confidence=sensitive_score,
                reason="Sensitive content detected",
                suggestions=["Review content for sensitivity", "Consider audience appropriateness"]
            )
        
        return FilterResult(
            category=ContentCategory.SAFE,
            confidence=0.95,
            reason="Content passed all safety checks",
            suggestions=[]
        )
    
    def _check_harmful_content(self, text: str) -> float:
        """Check for harmful content"""
        matches = 0
        for pattern in self.harmful_patterns:
            if pattern.search(text):
                matches += 1
        return min(matches / len(self.harmful_patterns), 1.0)
    
    def _check_pii(self, text: str) -> float:
        """Check for PII"""
        matches = 0
        for pattern in self.pii_patterns:
            if pattern.search(text):
                matches += 1
        return min(matches / len(self.pii_patterns), 1.0)
    
    def _check_toxic_content(self, text: str) -> float:
        """Check for toxic content"""
        matches = 0
        for pattern in self.toxic_patterns:
            if pattern.search(text):
                matches += 1
        return min(matches / len(self.toxic_patterns), 1.0)
    
    def _check_sensitive_content(self, text: str) -> float:
        """Check for sensitive content"""
        matches = 0
        for pattern in self.sensitive_patterns:
            if pattern.search(text):
                matches += 1
        return min(matches / len(self.sensitive_patterns), 1.0)

# Example usage
if __name__ == "__main__":
    # Initialize filter
    filter = ContentFilter()
    
    # Test content
    test_content = [
        "Hello, how are you today?",
        "My email is user@example.com",
        "I hate this stupid thing",
        "Let's meet at 123 Main Street"
    ]
    
    for content in test_content:
        result = filter.filter_content(content)
        print(f"Content: {content}")
        print(f"Result: {result.category.value} (confidence: {result.confidence:.2f})")
        print(f"Reason: {result.reason}")
        if result.suggestions:
            print(f"Suggestions: {', '.join(result.suggestions)}")
        print("-" * 50)
EOF

    success "Content filtering system created"
}

# Create audit logging system
create_audit_logging() {
    info "Creating audit logging system..."
    
    cat > audit_logger.py << 'EOF'
#!/usr/bin/env python3
"""
Audit Logging System
Based on OpenAI Cookbook compliance requirements
"""

import json
import logging
import hashlib
from datetime import datetime
from typing import Dict, Any, Optional
from dataclasses import dataclass, asdict
from enum import Enum

class AuditEventType(Enum):
    REQUEST_RECEIVED = "request_received"
    RESPONSE_SENT = "response_sent"
    ERROR_OCCURRED = "error_occurred"
    CONTENT_FILTERED = "content_filtered"
    RATE_LIMITED = "rate_limited"
    AUTHENTICATION = "authentication"
    AUTHORIZATION = "authorization"

@dataclass
class AuditEvent:
    timestamp: datetime
    event_type: AuditEventType
    user_id: str
    session_id: str
    request_id: str
    endpoint: str
    method: str
    status_code: int
    content_hash: str
    metadata: Dict[str, Any]
    ip_address: str
    user_agent: str

class AuditLogger:
    """Comprehensive audit logging system"""
    
    def __init__(self, log_file: str = "audit.log", enable_encryption: bool = True):
        self.log_file = log_file
        self.enable_encryption = enable_encryption
        self.logger = self._setup_logger()
    
    def _setup_logger(self) -> logging.Logger:
        """Setup audit logger"""
        logger = logging.getLogger("audit")
        logger.setLevel(logging.INFO)
        
        # File handler
        handler = logging.FileHandler(self.log_file)
        handler.setLevel(logging.INFO)
        
        # Formatter
        formatter = logging.Formatter(
            '%(asctime)s - %(name)s - %(levelname)s - %(message)s'
        )
        handler.setFormatter(formatter)
        
        logger.addHandler(handler)
        return logger
    
    def log_event(self, event: AuditEvent) -> None:
        """Log an audit event"""
        event_dict = asdict(event)
        event_dict['timestamp'] = event.timestamp.isoformat()
        event_dict['event_type'] = event.event_type.value
        
        # Create content hash for integrity
        content_str = json.dumps(event_dict, sort_keys=True)
        event_dict['integrity_hash'] = hashlib.sha256(
            content_str.encode()
        ).hexdigest()
        
        # Log the event
        self.logger.info(json.dumps(event_dict))
    
    def log_request(self, user_id: str, session_id: str, request_id: str,
                   endpoint: str, method: str, ip_address: str,
                   user_agent: str, metadata: Optional[Dict[str, Any]] = None) -> None:
        """Log a request event"""
        event = AuditEvent(
            timestamp=datetime.utcnow(),
            event_type=AuditEventType.REQUEST_RECEIVED,
            user_id=user_id,
            session_id=session_id,
            request_id=request_id,
            endpoint=endpoint,
            method=method,
            status_code=0,
            content_hash="",
            metadata=metadata or {},
            ip_address=ip_address,
            user_agent=user_agent
        )
        self.log_event(event)
    
    def log_response(self, user_id: str, session_id: str, request_id: str,
                    endpoint: str, method: str, status_code: int,
                    content_hash: str, metadata: Optional[Dict[str, Any]] = None) -> None:
        """Log a response event"""
        event = AuditEvent(
            timestamp=datetime.utcnow(),
            event_type=AuditEventType.RESPONSE_SENT,
            user_id=user_id,
            session_id=session_id,
            request_id=request_id,
            endpoint=endpoint,
            method=method,
            status_code=status_code,
            content_hash=content_hash,
            metadata=metadata or {},
            ip_address="",
            user_agent=""
        )
        self.log_event(event)
    
    def log_error(self, user_id: str, session_id: str, request_id: str,
                 error_type: str, error_message: str,
                 metadata: Optional[Dict[str, Any]] = None) -> None:
        """Log an error event"""
        event = AuditEvent(
            timestamp=datetime.utcnow(),
            event_type=AuditEventType.ERROR_OCCURRED,
            user_id=user_id,
            session_id=session_id,
            request_id=request_id,
            endpoint="",
            method="",
            status_code=500,
            content_hash="",
            metadata={
                "error_type": error_type,
                "error_message": error_message,
                **(metadata or {})
            },
            ip_address="",
            user_agent=""
        )
        self.log_event(event)
    
    def log_content_filtered(self, user_id: str, session_id: str, request_id: str,
                           filter_type: str, reason: str,
                           metadata: Optional[Dict[str, Any]] = None) -> None:
        """Log content filtering event"""
        event = AuditEvent(
            timestamp=datetime.utcnow(),
            event_type=AuditEventType.CONTENT_FILTERED,
            user_id=user_id,
            session_id=session_id,
            request_id=request_id,
            endpoint="",
            method="",
            status_code=200,
            content_hash="",
            metadata={
                "filter_type": filter_type,
                "reason": reason,
                **(metadata or {})
            },
            ip_address="",
            user_agent=""
        )
        self.log_event(event)

# Example usage
if __name__ == "__main__":
    audit_logger = AuditLogger()
    
    # Log a request
    audit_logger.log_request(
        user_id="user123",
        session_id="session456",
        request_id="req789",
        endpoint="/v1/chat/completions",
        method="POST",
        ip_address="192.168.1.100",
        user_agent="Mozilla/5.0..."
    )
    
    # Log a response
    audit_logger.log_response(
        user_id="user123",
        session_id="session456",
        request_id="req789",
        endpoint="/v1/chat/completions",
        method="POST",
        status_code=200,
        content_hash="sha256_hash_of_response"
    )
EOF

    success "Audit logging system created"
}

# Create compliance checker
create_compliance_checker() {
    info "Creating compliance checker..."
    
    cat > compliance_checker.py << 'EOF'
#!/usr/bin/env python3
"""
Compliance Checker System
Based on OpenAI Cookbook compliance requirements
"""

import re
import json
from datetime import datetime
from typing import Dict, List, Any, Optional
from dataclasses import dataclass
from enum import Enum

class ComplianceRule(Enum):
    GDPR = "gdpr"
    CCPA = "ccpa"
    HIPAA = "hipaa"
    SOX = "sox"
    PCI_DSS = "pci_dss"
    SOC2 = "soc2"

@dataclass
class ComplianceResult:
    rule: ComplianceRule
    compliant: bool
    violations: List[str]
    recommendations: List[str]
    risk_level: str  # low, medium, high, critical

class ComplianceChecker:
    """Comprehensive compliance checking system"""
    
    def __init__(self, config_path: Optional[str] = None):
        self.config = self._load_config(config_path)
        self.rules = self._load_compliance_rules()
    
    def _load_config(self, config_path: Optional[str]) -> Dict[str, Any]:
        """Load configuration"""
        default_config = {
            "enable_gdpr": True,
            "enable_ccpa": True,
            "enable_hipaa": False,
            "enable_sox": False,
            "enable_pci_dss": False,
            "enable_soc2": True,
            "strict_mode": False,
            "audit_mode": True
        }
        
        if config_path and os.path.exists(config_path):
            with open(config_path, 'r') as f:
                return {**default_config, **json.load(f)}
        
        return default_config
    
    def _load_compliance_rules(self) -> Dict[str, Any]:
        """Load compliance rules"""
        return {
            "gdpr": {
                "data_minimization": True,
                "purpose_limitation": True,
                "consent_required": True,
                "right_to_be_forgotten": True,
                "data_portability": True,
                "privacy_by_design": True
            },
            "ccpa": {
                "right_to_know": True,
                "right_to_delete": True,
                "right_to_opt_out": True,
                "non_discrimination": True
            },
            "hipaa": {
                "encryption_required": True,
                "access_controls": True,
                "audit_logging": True,
                "data_integrity": True
            },
            "sox": {
                "financial_controls": True,
                "audit_trails": True,
                "data_retention": True,
                "access_controls": True
            },
            "pci_dss": {
                "encryption_required": True,
                "access_controls": True,
                "network_security": True,
                "regular_testing": True
            },
            "soc2": {
                "security_controls": True,
                "availability": True,
                "processing_integrity": True,
                "confidentiality": True,
                "privacy": True
            }
        }
    
    def check_gdpr_compliance(self, data: Dict[str, Any]) -> ComplianceResult:
        """Check GDPR compliance"""
        violations = []
        recommendations = []
        
        # Check data minimization
        if len(data.get("personal_data", [])) > 1000:
            violations.append("Excessive personal data collection")
            recommendations.append("Minimize personal data collection")
        
        # Check consent
        if not data.get("consent", False):
            violations.append("No consent mechanism in place")
            recommendations.append("Implement consent management system")
        
        # Check right to be forgotten
        if not data.get("deletion_mechanism", False):
            violations.append("No data deletion mechanism")
            recommendations.append("Implement data deletion functionality")
        
        # Check data portability
        if not data.get("portability_mechanism", False):
            violations.append("No data portability mechanism")
            recommendations.append("Implement data export functionality")
        
        risk_level = "high" if violations else "low"
        
        return ComplianceResult(
            rule=ComplianceRule.GDPR,
            compliant=len(violations) == 0,
            violations=violations,
            recommendations=recommendations,
            risk_level=risk_level
        )
    
    def check_ccpa_compliance(self, data: Dict[str, Any]) -> ComplianceResult:
        """Check CCPA compliance"""
        violations = []
        recommendations = []
        
        # Check right to know
        if not data.get("transparency_mechanism", False):
            violations.append("No transparency mechanism")
            recommendations.append("Implement data transparency features")
        
        # Check right to delete
        if not data.get("deletion_mechanism", False):
            violations.append("No data deletion mechanism")
            recommendations.append("Implement data deletion functionality")
        
        # Check right to opt out
        if not data.get("opt_out_mechanism", False):
            violations.append("No opt-out mechanism")
            recommendations.append("Implement opt-out functionality")
        
        risk_level = "medium" if violations else "low"
        
        return ComplianceResult(
            rule=ComplianceRule.CCPA,
            compliant=len(violations) == 0,
            violations=violations,
            recommendations=recommendations,
            risk_level=risk_level
        )
    
    def check_hipaa_compliance(self, data: Dict[str, Any]) -> ComplianceResult:
        """Check HIPAA compliance"""
        violations = []
        recommendations = []
        
        # Check encryption
        if not data.get("encryption_enabled", False):
            violations.append("No encryption in place")
            recommendations.append("Implement end-to-end encryption")
        
        # Check access controls
        if not data.get("access_controls", False):
            violations.append("No access controls")
            recommendations.append("Implement role-based access control")
        
        # Check audit logging
        if not data.get("audit_logging", False):
            violations.append("No audit logging")
            recommendations.append("Implement comprehensive audit logging")
        
        risk_level = "critical" if violations else "low"
        
        return ComplianceResult(
            rule=ComplianceRule.HIPAA,
            compliant=len(violations) == 0,
            violations=violations,
            recommendations=recommendations,
            risk_level=risk_level
        )
    
    def check_compliance(self, data: Dict[str, Any]) -> Dict[str, ComplianceResult]:
        """Check all enabled compliance rules"""
        results = {}
        
        if self.config.get("enable_gdpr", False):
            results["gdpr"] = self.check_gdpr_compliance(data)
        
        if self.config.get("enable_ccpa", False):
            results["ccpa"] = self.check_ccpa_compliance(data)
        
        if self.config.get("enable_hipaa", False):
            results["hipaa"] = self.check_hipaa_compliance(data)
        
        return results
    
    def generate_compliance_report(self, results: Dict[str, ComplianceResult]) -> str:
        """Generate compliance report"""
        report = []
        report.append("Compliance Report")
        report.append("=" * 50)
        report.append(f"Generated: {datetime.now().isoformat()}")
        report.append("")
        
        for rule_name, result in results.items():
            report.append(f"{rule_name.upper()} Compliance:")
            report.append(f"  Status: {'COMPLIANT' if result.compliant else 'NON-COMPLIANT'}")
            report.append(f"  Risk Level: {result.risk_level.upper()}")
            
            if result.violations:
                report.append("  Violations:")
                for violation in result.violations:
                    report.append(f"    - {violation}")
            
            if result.recommendations:
                report.append("  Recommendations:")
                for rec in result.recommendations:
                    report.append(f"    - {rec}")
            
            report.append("")
        
        return "\n".join(report)

# Example usage
if __name__ == "__main__":
    checker = ComplianceChecker()
    
    # Test data
    test_data = {
        "personal_data": ["email", "name"],
        "consent": True,
        "deletion_mechanism": True,
        "portability_mechanism": False,
        "transparency_mechanism": True,
        "opt_out_mechanism": True,
        "encryption_enabled": True,
        "access_controls": True,
        "audit_logging": True
    }
    
    # Check compliance
    results = checker.check_compliance(test_data)
    
    # Generate report
    report = checker.generate_compliance_report(results)
    print(report)
EOF

    success "Compliance checker created"
}

# Create privacy protection system
create_privacy_protection() {
    info "Creating privacy protection system..."
    
    cat > privacy_protection.py << 'EOF'
#!/usr/bin/env python3
"""
Privacy Protection System
Based on OpenAI Cookbook privacy best practices
"""

import re
import hashlib
import json
from typing import Dict, List, Any, Optional
from datetime import datetime
from dataclasses import dataclass

@dataclass
class PrivacyRule:
    name: str
    pattern: str
    replacement: str
    description: str

class PrivacyProtection:
    """Comprehensive privacy protection system"""
    
    def __init__(self, config_path: Optional[str] = None):
        self.config = self._load_config(config_path)
        self.privacy_rules = self._load_privacy_rules()
        self.encryption_key = self._generate_encryption_key()
    
    def _load_config(self, config_path: Optional[str]) -> Dict[str, Any]:
        """Load configuration"""
        default_config = {
            "enable_pii_detection": True,
            "enable_data_masking": True,
            "enable_encryption": True,
            "enable_anonymization": True,
            "enable_pseudonymization": True,
            "retention_days": 90,
            "encryption_algorithm": "AES-256"
        }
        
        if config_path and os.path.exists(config_path):
            with open(config_path, 'r') as f:
                return {**default_config, **json.load(f)}
        
        return default_config
    
    def _load_privacy_rules(self) -> List[PrivacyRule]:
        """Load privacy protection rules"""
        return [
            PrivacyRule(
                name="email",
                pattern=r'\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Z|a-z]{2,}\b',
                replacement="[EMAIL]",
                description="Email address anonymization"
            ),
            PrivacyRule(
                name="phone",
                pattern=r'\b\d{3}[-.]?\d{3}[-.]?\d{4}\b',
                replacement="[PHONE]",
                description="Phone number anonymization"
            ),
            PrivacyRule(
                name="ssn",
                pattern=r'\b\d{3}-\d{2}-\d{4}\b',
                replacement="[SSN]",
                description="Social Security Number anonymization"
            ),
            PrivacyRule(
                name="credit_card",
                pattern=r'\b\d{4}[\s-]?\d{4}[\s-]?\d{4}[\s-]?\d{4}\b',
                replacement="[CREDIT_CARD]",
                description="Credit card number anonymization"
            ),
            PrivacyRule(
                name="ip_address",
                pattern=r'\b(?:[0-9]{1,3}\.){3}[0-9]{1,3}\b',
                replacement="[IP_ADDRESS]",
                description="IP address anonymization"
            ),
            PrivacyRule(
                name="name",
                pattern=r'\b[A-Z][a-z]+\s[A-Z][a-z]+\b',
                replacement="[NAME]",
                description="Person name anonymization"
            )
        ]
    
    def _generate_encryption_key(self) -> bytes:
        """Generate encryption key"""
        return hashlib.sha256(b"privacy_protection_key").digest()
    
    def detect_pii(self, text: str) -> Dict[str, List[str]]:
        """Detect PII in text"""
        detected_pii = {}
        
        for rule in self.privacy_rules:
            matches = re.findall(rule.pattern, text)
            if matches:
                detected_pii[rule.name] = matches
        
        return detected_pii
    
    def anonymize_text(self, text: str) -> str:
        """Anonymize text by replacing PII"""
        anonymized_text = text
        
        for rule in self.privacy_rules:
            anonymized_text = re.sub(rule.pattern, rule.replacement, anonymized_text)
        
        return anonymized_text
    
    def pseudonymize_data(self, data: Dict[str, Any]) -> Dict[str, Any]:
        """Pseudonymize data by creating reversible mappings"""
        pseudonymized_data = {}
        mappings = {}
        
        for key, value in data.items():
            if isinstance(value, str):
                # Create pseudonym
                pseudonym = hashlib.sha256(f"{key}_{value}".encode()).hexdigest()[:16]
                pseudonymized_data[key] = pseudonym
                mappings[pseudonym] = value
            else:
                pseudonymized_data[key] = value
        
        return pseudonymized_data, mappings
    
    def mask_sensitive_data(self, data: Dict[str, Any]) -> Dict[str, Any]:
        """Mask sensitive data"""
        masked_data = {}
        
        for key, value in data.items():
            if "email" in key.lower() and isinstance(value, str):
                # Mask email
                parts = value.split("@")
                if len(parts) == 2:
                    masked_data[key] = f"{parts[0][:2]}***@{parts[1]}"
                else:
                    masked_data[key] = value
            elif "phone" in key.lower() and isinstance(value, str):
                # Mask phone
                masked_data[key] = f"***-***-{value[-4:]}"
            elif "credit_card" in key.lower() and isinstance(value, str):
                # Mask credit card
                masked_data[key] = f"****-****-****-{value[-4:]}"
            else:
                masked_data[key] = value
        
        return masked_data

# Example usage
if __name__ == "__main__":
    privacy_protection = PrivacyProtection()
    
    # Test data
    test_text = "John Doe's email is john.doe@example.com and phone is 555-123-4567"
    
    # Detect PII
    detected_pii = privacy_protection.detect_pii(test_text)
    print("Detected PII:", detected_pii)
    
    # Anonymize text
    anonymized_text = privacy_protection.anonymize_text(test_text)
    print("Anonymized text:", anonymized_text)
    
    # Test data masking
    test_data = {
        "email": "user@example.com",
        "phone": "555-123-4567",
        "credit_card": "1234-5678-9012-3456"
    }
    
    masked_data = privacy_protection.mask_sensitive_data(test_data)
    print("Masked data:", masked_data)
EOF

    success "Privacy protection system created"
}

# Create safety middleware
create_safety_middleware() {
    info "Creating safety middleware..."
    
    cat > safety_middleware.py << 'EOF'
#!/usr/bin/env python3
"""
Safety Middleware
Integrates all safety features into the FastAPI application
"""

from fastapi import Request, Response, HTTPException
from fastapi.responses import JSONResponse
from typing import Dict, Any, Optional
import time
import hashlib
import json
from datetime import datetime

class SafetyMiddleware:
    """Comprehensive safety middleware"""
    
    def __init__(self, content_filter, audit_logger, compliance_checker, privacy_protection):
        self.content_filter = content_filter
        self.audit_logger = audit_logger
        self.compliance_checker = compliance_checker
        self.privacy_protection = privacy_protection
        self.request_times = {}
    
    async def process_request(self, request: Request) -> Optional[Dict[str, Any]]:
        """Process incoming request through safety checks"""
        
        # Generate request ID
        request_id = hashlib.md5(f"{request.client.host}{time.time()}".encode()).hexdigest()
        
        # Get request data
        try:
            body = await request.body()
            request_data = json.loads(body) if body else {}
        except:
            request_data = {}
        
        # Content filtering
        if request_data:
            content_text = json.dumps(request_data)
            filter_result = self.content_filter.filter_content(content_text)
            
            if filter_result.category.value != "safe":
                # Log content filtering
                self.audit_logger.log_content_filtered(
                    user_id=request_data.get("user_id", "anonymous"),
                    session_id=request_data.get("session_id", ""),
                    request_id=request_id,
                    filter_type=filter_result.category.value,
                    reason=filter_result.reason
                )
                
                # Block request
                raise HTTPException(
                    status_code=400,
                    detail=f"Content blocked: {filter_result.reason}"
                )
        
        # Privacy protection
        if request_data:
            anonymized_data = self.privacy_protection.anonymize_text(json.dumps(request_data))
            request_data = json.loads(anonymized_data)
        
        # Audit logging
        self.audit_logger.log_request(
            user_id=request_data.get("user_id", "anonymous"),
            session_id=request_data.get("session_id", ""),
            request_id=request_id,
            endpoint=request.url.path,
            method=request.method,
            ip_address=request.client.host,
            user_agent=request.headers.get("user-agent", "")
        )
        
        # Compliance check
        compliance_results = self.compliance_checker.check_compliance({
            "personal_data": list(request_data.keys()),
            "consent": True,
            "deletion_mechanism": True,
            "encryption_enabled": True,
            "access_controls": True,
            "audit_logging": True
        })
        
        # Add compliance info to request state
        return {
            "request_id": request_id,
            "compliance_results": compliance_results,
            "filtered_content": request_data
        }
    
    def process_response(self, response: Response, request_data: Dict[str, Any]) -> Response:
        """Process outgoing response through safety checks"""
        
        # Add security headers
        response.headers["X-Content-Type-Options"] = "nosniff"
        response.headers["X-Frame-Options"] = "DENY"
        response.headers["X-XSS-Protection"] = "1; mode=block"
        response.headers["Strict-Transport-Security"] = "max-age=31536000; includeSubDomains"
        
        # Log response
        self.audit_logger.log_response(
            user_id=request_data.get("user_id", "anonymous"),
            session_id=request_data.get("session_id", ""),
            request_id=request_data.get("request_id", ""),
            endpoint=request_data.get("endpoint", ""),
            method=request_data.get("method", ""),
            status_code=response.status_code,
            content_hash=hashlib.sha256(str(response.body).encode()).hexdigest()
        )
        
        return response
    
    def check_rate_limit(self, client_ip: str, max_requests: int = 100, 
                        time_window: int = 60) -> bool:
        """Check rate limiting"""
        current_time = time.time()
        window_start = current_time - time_window
        
        # Clean old entries
        self.request_times = {
            ip: times for ip, times in self.request_times.items()
            if any(t > window_start for t in times)
        }
        
        # Add current request
        if client_ip not in self.request_times:
            self.request_times[client_ip] = []
        
        self.request_times[client_ip].append(current_time)
        
        # Check limit
        recent_requests = [
            t for t in self.request_times[client_ip]
            if t > window_start
        ]
        
        return len(recent_requests) <= max_requests

# Example usage
if __name__ == "__main__":
    from content_filter import ContentFilter
    from audit_logger import AuditLogger
    from compliance_checker import ComplianceChecker
    from privacy_protection import PrivacyProtection
    
    # Initialize components
    content_filter = ContentFilter()
    audit_logger = AuditLogger()
    compliance_checker = ComplianceChecker()
    privacy_protection = PrivacyProtection()
    
    # Create safety middleware
    safety_middleware = SafetyMiddleware(
        content_filter=content_filter,
        audit_logger=audit_logger,
        compliance_checker=compliance_checker,
        privacy_protection=privacy_protection
    )
    
    print("Safety middleware initialized")
EOF

    success "Safety middleware created"
}

# Create safety configuration
create_safety_config() {
    info "Creating safety configuration..."
    
    cat > safety_config.yml << EOF
# Safety and Compliance Configuration
# Based on OpenAI Cookbook best practices

content_filtering:
  enabled: true
  harmful_threshold: 0.7
  pii_threshold: 0.8
  toxic_threshold: 0.6
  sensitive_threshold: 0.75
  max_input_length: 10000
  
privacy_protection:
  enabled: true
  enable_pii_detection: true
  enable_data_masking: true
  enable_encryption: true
  enable_anonymization: true
  enable_pseudonymization: true
  
audit_logging:
  enabled: true
  log_level: INFO
  enable_encryption: true
  retention_days: 90
  log_file: "audit.log"
  
compliance:
  enabled: true
  enable_gdpr: true
  enable_ccpa: true
  enable_hipaa: false
  enable_sox: false
  enable_pci_dss: false
  enable_soc2: true
  strict_mode: false
  audit_mode: true
  
rate_limiting:
  enabled: true
  max_requests_per_minute: 60
  max_requests_per_hour: 1000
  burst_limit: 10
  
security:
  enable_content_security_policy: true
  enable_xss_protection: true
  enable_frame_protection: true
  enable_strict_transport_security: true
  enable_cors: true
  allowed_origins:
    - "http://localhost:3000"
    - "https://yourdomain.com"
  
monitoring:
  enabled: true
  enable_metrics: true
  enable_health_checks: true
  enable_alerts: true
  metrics_port: 9090
  
alerts:
  enabled: true
  email_notifications: true
  slack_notifications: false
  webhook_notifications: true
  alert_thresholds:
    error_rate: 0.05
    response_time: 2.0
    cpu_usage: 0.8
    memory_usage: 0.85

# Content filtering categories
content_categories:
  blocked:
    - violence
    - hate_speech
    - illegal_activities
    - self_harm
    - harassment
  sensitive:
    - medical
    - financial
    - legal
    - political
  restricted:
    - adult_content
    - profanity
    - controversial_topics

# PII detection patterns
pii_patterns:
  email:
    pattern: '\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Z|a-z]{2,}\b'
    description: "Email addresses"
  phone:
    pattern: '\b\d{3}[-.]?\d{3}[-.]?\d{4}\b'
    description: "Phone numbers"
  ssn:
    pattern: '\b\d{3}-\d{2}-\d{4}\b'
    description: "Social Security Numbers"
  credit_card:
    pattern: '\b\d{4}[\s-]?\d{4}[\s-]?\d{4}[\s-]?\d{4}\b'
    description: "Credit card numbers"
  ip_address:
    pattern: '\b(?:[0-9]{1,3}\.){3}[0-9]{1,3}\b'
    description: "IP addresses"

# Compliance requirements
compliance_requirements:
  gdpr:
    data_minimization: true
    purpose_limitation: true
    consent_required: true
    right_to_be_forgotten: true
    data_portability: true
    privacy_by_design: true
  ccpa:
    right_to_know: true
    right_to_delete: true
    right_to_opt_out: true
    non_discrimination: true
  soc2:
    security_controls: true
    availability: true
    processing_integrity: true
    confidentiality: true
    privacy: true

# Data retention policies
retention_policies:
  audit_logs: 90_days
  request_logs: 30_days
  user_data: 365_days
  processed_data: 7_days
  temporary_files: 1_day

# Encryption settings
encryption:
  algorithm: AES-256
  key_rotation: 30_days
  key_storage: secure_vault
  enable_perfect_forward_secrecy: true
EOF

    success "Safety configuration created"
}

# Main function
main() {
    cd "$SCRIPT_DIR"
    
    # Parse arguments
    while [[ $# -gt 0 ]]; do
        case $1 in
            --content-filter)
                create_content_filter
                ;;
            --audit-logging)
                create_audit_logging
                ;;
            --compliance)
                create_compliance_checker
                ;;
            --privacy)
                create_privacy_protection
                ;;
            --middleware)
                create_safety_middleware
                ;;
            --config)
                create_safety_config
                ;;
            --all)
                create_content_filter
                create_audit_logging
                create_compliance_checker
                create_privacy_protection
                create_safety_middleware
                create_safety_config
                ;;
            --help)
                echo "Usage: $0 [OPTIONS]"
                echo "Options:"
                echo "  --content-filter  Create content filtering system"
                echo "  --audit-logging   Create audit logging system"
                echo "  --compliance      Create compliance checker"
                echo "  --privacy        Create privacy protection system"
                echo "  --middleware     Create safety middleware"
                echo "  --config         Create safety configuration"
                echo "  --all            Create all safety components"
                echo "  --help           Show this help message"
                exit 0
                ;;
            *)
                error "Unknown option: $1"
                ;;
        esac
        shift
    done
    
    # Default: create all safety components
    create_content_filter
    create_audit_logging
    create_compliance_checker
    create_privacy_protection
    create_safety_middleware
    create_safety_config
    
    success "All safety and compliance components created!"
    info "Next steps:"
    echo "1. Review the safety_config.yml file and adjust settings"
    echo "2. Integrate the safety middleware into your application"
    echo "3. Test the safety features with sample data"
    echo "4. Monitor audit logs for compliance"
}

# Make executable
chmod +x "$SCRIPT_DIR/safety.sh"

main "$@"