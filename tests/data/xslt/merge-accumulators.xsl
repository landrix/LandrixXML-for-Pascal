<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="xs f err">
<!-- xsl:merge-source with for-each-source: the accumulators of
     use-accumulators are applicable to its documents (XTDE3362 for
     another one), none without the attribute. same: the document is not
     the node doc() gives when not all accumulators are applicable (XSLT
     3.0 18.1, as for xsl:source-document; Saxon gives the node of doc()),
     so the expected result is in merge-accumulators.ours -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:accumulator name="n" initial-value="0"><xsl:accumulator-rule match="e" select="$value + 1"/></xsl:accumulator>
<xsl:accumulator name="m" initial-value="0"><xsl:accumulator-rule match="e" select="$value + 10"/></xsl:accumulator>
<xsl:template match="/">
<out>
<xsl:merge>
  <xsl:merge-source name="x" for-each-source="'_merge-a.xml', '_merge-b.xml'" select="log/e" use-accumulators="n">
    <xsl:merge-key select="xs:integer(@k)"/>
  </xsl:merge-source>
  <xsl:merge-action>
    <g k="{current-merge-key()}" n="{current-merge-group()/accumulator-before('n')}"
      same="{root(.) is doc('_merge-a.xml') or root(.) is doc('_merge-b.xml')}">
      <xsl:try><xsl:value-of select="accumulator-before('m')"/><xsl:catch select="string($err:code)"/></xsl:try>
    </g>
  </xsl:merge-action>
</xsl:merge>
<none>
  <xsl:merge>
    <xsl:merge-source for-each-source="'_merge-b.xml'" select="log/e">
      <xsl:merge-key select="xs:integer(@k)"/>
    </xsl:merge-source>
    <xsl:merge-action>
      <g k="{current-merge-key()}">
        <xsl:try><xsl:value-of select="accumulator-before('n')"/><xsl:catch select="string($err:code)"/></xsl:try>
      </g>
    </xsl:merge-action>
  </xsl:merge>
</none>
<all>
  <xsl:merge>
    <xsl:merge-source for-each-source="'_merge-b.xml'" select="log/e" use-accumulators="#all">
      <xsl:merge-key select="xs:integer(@k)"/>
    </xsl:merge-source>
    <xsl:merge-action>
      <g k="{current-merge-key()}" n="{accumulator-before('n')}" m="{accumulator-after('m')}"/>
    </xsl:merge-action>
  </xsl:merge>
</all>
</out>
</xsl:template>
</xsl:stylesheet>
