<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:context-item use="absent" with an as attribute: XTSE3088 -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="#all">
  <xsl:template name="t">
    <xsl:context-item use="absent" as="xs:integer"/>
    <t/>
  </xsl:template>
  <xsl:template match="/">
    <out><xsl:call-template name="t"/></out>
  </xsl:template>
</xsl:stylesheet>
