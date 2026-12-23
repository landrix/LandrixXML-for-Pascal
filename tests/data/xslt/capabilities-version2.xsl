<?xml version="1.0" encoding="UTF-8"?>
<!-- What the processor says about itself: the elements and functions of
     XSLT 3.0 and the system properties of XSLT 3.0 20.4.4,
     in a stylesheet of version 2.0 the same -->
<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:variable name="elements" select="tokenize('accept accumulator accumulator-rule analyze-string apply-imports
        apply-templates array assert attribute attribute-set break
        call-function call-template catch character-map choose comment
        context-item copy copy-of decimal-format document element evaluate
        expose fallback for-each for-each-group fork function
        global-context-item if import import-schema include iterate key map
        map-entry matching-substring merge merge-action merge-key merge-source
        message mode namespace namespace-alias next-iteration next-match
        non-matching-substring number on-completion on-empty on-non-empty
        otherwise output output-character override package param perform-sort
        preserve-space processing-instruction result-document sequence sort
        source-document strip-space stylesheet template text transform try
        use-package value-of variable when where-populated with-param
        no-such-element', '\s+')"/>
  <xsl:variable name="functions" select="tokenize('accumulator-after#1 accumulator-before#1 available-system-properties#0
        copy-of#0 copy-of#1 current#0 current-group#0 current-grouping-key#0
        current-merge-group#0 current-merge-group#1 current-merge-key#0
        current-output-uri#0 document#1 document#2 element-available#1
        function-available#1 function-available#2 key#2 key#3 regex-group#1
        snapshot#0 snapshot#1 stream-available#1 system-property#1
        type-available#1 unparsed-entity-public-id#1
        unparsed-entity-public-id#2 unparsed-entity-uri#1
        unparsed-entity-uri#2 key#1 no-such-function#0', '\s+')"/>
  <xsl:variable name="properties" select="('version', 'is-schema-aware', 'supports-serialization',
      'supports-backwards-compatibility', 'supports-streaming', 'supports-dynamic-evaluation',
      'supports-higher-order-functions', 'xpath-version', 'no-such-property')"/>
  <xsl:template match="/">
    <out><xsl:text>&#10;</xsl:text>
      <xsl:for-each select="$elements">
        <e n="{.}" a="{element-available(concat('xsl:', .))}"/><xsl:text>&#10;</xsl:text>
      </xsl:for-each>
      <xsl:for-each select="$functions">
        <f n="{.}" a="{function-available(substring-before(., '#'), xs:integer(substring-after(., '#')))}"
          xmlns:xs="http://www.w3.org/2001/XMLSchema"/><xsl:text>&#10;</xsl:text>
      </xsl:for-each>
      <xsl:for-each select="$properties">
        <p n="{.}" v="{system-property(concat('xsl:', .))}"/><xsl:text>&#10;</xsl:text>
      </xsl:for-each>
      <static evaluate="yes"><xsl:attribute name="version" use-when="system-property('xsl:version') = '3.0'">3.0</xsl:attribute>
        <xsl:attribute name="map" use-when="element-available('xsl:map')">true</xsl:attribute>
        <xsl:attribute name="evaluate" use-when="element-available('xsl:evaluate') and
          system-property('xsl:supports-dynamic-evaluation') = 'yes'">true</xsl:attribute>
        <xsl:attribute name="properties" use-when="function-available('available-system-properties', 0)">true</xsl:attribute>
      </static>
    </out>
  </xsl:template>
</xsl:stylesheet>
