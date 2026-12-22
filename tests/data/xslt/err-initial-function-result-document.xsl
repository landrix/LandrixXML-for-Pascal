<?xml version="1.0" encoding="UTF-8"?>
<!-- XSLT 3.0 2.3.5: the initial function runs in temporary output state:
     xsl:result-document is XTDE1480. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:f="urn:f" exclude-result-prefixes="f">
  <xsl:function name="f:r" visibility="public">
    <xsl:result-document href="x.xml"><x/></xsl:result-document>
  </xsl:function>
</xsl:stylesheet>
