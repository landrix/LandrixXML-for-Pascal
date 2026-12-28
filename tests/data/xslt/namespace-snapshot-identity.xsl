<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- the snapshot of a namespace node is the node its parent has -->
<xsl:output omit-xml-declaration="yes"/>
<xsl:template match="/"><xsl:variable name="s" select="snapshot(/*/*/namespace::q)"/>
<o><xsl:value-of select="$s is $s/../namespace::q, count($s | $s/../namespace::q)"/></o></xsl:template>
</xsl:stylesheet>
