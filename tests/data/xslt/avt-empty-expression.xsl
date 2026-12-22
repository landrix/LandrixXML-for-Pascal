<?xml version="1.0" encoding="UTF-8"?>
<!-- XSLT 3.0 5.6.1: an expression in an attribute value template that is
     absent or only white space and comments is a zero-length string (also
     in a module of version 2.0). -->
<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output omit-xml-declaration="yes"/>
  <xsl:template match="/">
    <out a="x{}y{ }z" b="{(:c:)}" c="{}"><xsl:attribute name="n{}">v</xsl:attribute></out>
  </xsl:template>
</xsl:stylesheet>
