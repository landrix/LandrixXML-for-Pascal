<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="xs f err">
<!-- xsl:merge-source: use-accumulators and streamable="no" without
     for-each-source are accepted and change nothing (the accumulators of
     the nodes that for-each-item or select give stay as they are;
     streamable="yes": case merge-streamable) -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:accumulator name="n" initial-value="0"><xsl:accumulator-rule match="e" select="$value + 1"/></xsl:accumulator>
<xsl:accumulator name="m" initial-value="0"><xsl:accumulator-rule match="e" select="$value + 10"/></xsl:accumulator>
<xsl:template match="/">
<out>
<xsl:merge>
  <xsl:merge-source name="x" for-each-item="doc('_merge-a.xml')" select="log/e" use-accumulators="n"
    streamable="no">
    <xsl:merge-key select="xs:integer(@k)"/>
  </xsl:merge-source>
  <xsl:merge-source name="y" select="doc('_merge-b.xml')/log/e" use-accumulators="#all">
    <xsl:merge-key select="xs:integer(@k)"/>
  </xsl:merge-source>
  <xsl:merge-source name="z" select="doc('_merge-b.xml')/log/e" use-accumulators="">
    <xsl:merge-key select="xs:integer(@k)"/>
  </xsl:merge-source>
  <xsl:merge-action>
    <g k="{current-merge-key()}" n="{current-merge-group()/accumulator-before('n')}"
      m="{current-merge-group()/accumulator-before('m')}"/>
  </xsl:merge-action>
</xsl:merge>
</out>
</xsl:template>
</xsl:stylesheet>
