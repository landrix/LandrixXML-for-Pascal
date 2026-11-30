<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:p="urn:p" xmlns:t="urn:t" exclude-result-prefixes="p t">
<!-- EQNames (Q, the namespace URI in braces, the local name) in the name
     attributes of declarations and calls, as Saxon accepts them: a global
     parameter and variable, template parameters, a named template, a mode
     and a key; referenced by EQNames, by prefixed names and in XPath -->
<xsl:param name="Q{urn:p}g" select="'global'"/>
<xsl:variable name="Q{  urn:p   }v" select="concat($p:g, '-v')"/>
<xsl:key name="Q{urn:k}by" match="item" use="@id"/>
<xsl:decimal-format name="Q{}df" decimal-separator="!"/>
<xsl:template match="/">
  <out>
    <xsl:call-template name="Q{urn:t}named">
      <xsl:with-param name="Q{urn:p}a" select="1"/>
      <xsl:with-param name="p:b" select="2"/>
    </xsl:call-template>
    <xsl:apply-templates select="doc/item" mode="Q{urn:m}m"/>
    <v><xsl:value-of select="$Q{urn:p}v, $p:v"/></v>
    <k><xsl:value-of select="key('Q{urn:k}by', 'b')/@n"/></k>
    <d><xsl:value-of select="format-number(1.5, '0!0', 'Q{}df'), format-number(2.5, '0!0', 'df')"/></d>
    <f><xsl:value-of select="function-available('Q{http://www.w3.org/2005/xpath-functions}concat'),
      function-available('Q{urn:x}nothing'), element-available('Q{http://www.w3.org/1999/XSL/Transform}if'),
      system-property('Q{http://www.w3.org/1999/XSL/Transform}is-schema-aware')"/></f>
  </out>
</xsl:template>
<xsl:template name="t:named">
  <xsl:param name="p:a"/>
  <xsl:param name="Q{urn:p}b"/>
  <n a="{$Q{urn:p}a}" b="{$p:b}"/>
</xsl:template>
<xsl:template match="item" mode="Q{urn:m}m">
  <m><xsl:value-of select="@n"/></m>
</xsl:template>
</xsl:stylesheet>
