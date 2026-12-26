<?xml version="1.0" encoding="UTF-8"?>
<!-- the declarations of a key differ in the collation: XTSE1220 -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<xsl:output method="text"/>
<xsl:key name="k" match="a" use="." collation="http://www.w3.org/2005/xpath-functions/collation/html-ascii-case-insensitive"/>
<xsl:key name="k" match="b" use="."/>
<xsl:template match="/"><xsl:variable name="d"><a>x</a><b>X</b></xsl:variable><xsl:value-of select="count(key('k','X',$d))"/></xsl:template>
</xsl:stylesheet>
