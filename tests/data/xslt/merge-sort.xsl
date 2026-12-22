<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="xs f err">
<!-- xsl:merge: sort-before-merge, the anchor items of for-each-item (the
     focus of select: the anchor item, its position and their number),
     several merge keys, descending and data-type="number", a merge key
     that is empty (first, or last when descending), a merge key as a
     sequence constructor and one without select and content (the item);
     the merge keys see a singleton focus (position()); current-merge-key()
     gives the values as they were atomized (xs:untypedAtomic stays, and
     data-type="number" does not convert them); numbers of different
     types are one group -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:template match="/">
<out>
<anchors>
  <xsl:merge>
    <xsl:merge-source name="x" for-each-item="doc('_merge-b.xml'), doc('_merge-a.xml')" select="log/e"
      sort-before-merge="yes">
      <xsl:merge-key select="@k"/>
      <xsl:merge-key select="position()"/>
    </xsl:merge-source>
    <xsl:merge-source for-each-item="1 to 2" select="(., 3, 5, last() + 8, position() + 20) ! string(.)"
      sort-before-merge=" true ">
      <xsl:merge-key select="."/>
      <xsl:merge-key select="1"/>
    </xsl:merge-source>
    <xsl:merge-action>
      <g k="{current-merge-key()}" n="{count(current-merge-group())}" x="{current-merge-group('x')/@t}"
        all="{current-merge-group() ! (if (. instance of node()) then string(@t) else .)}"
        types="{current-merge-key() ! (if (. instance of xs:untypedAtomic) then 'u' else if (. instance of
          xs:string) then 's' else 'o')}"/>
    </xsl:merge-action>
  </xsl:merge>
</anchors>
<number>
  <xsl:merge>
    <xsl:merge-source name="x" select="doc('_merge-b.xml')/log/e" sort-before-merge="1">
      <xsl:merge-key select="@k" data-type="number" order="descending"/>
    </xsl:merge-source>
    <xsl:merge-source name="y" select="doc('_merge-a.xml')/log/(e, h)" sort-before-merge="yes">
      <xsl:merge-key select="@k" data-type="number" order="descending"/>
    </xsl:merge-source>
    <xsl:merge-source name="z" select="10, 0.5e1, 2" sort-before-merge="no">
      <xsl:merge-key select="." data-type="number" order="descending"/>
    </xsl:merge-source>
    <xsl:merge-action>
      <g k="{current-merge-key()}" n="{count(current-merge-group())}" empty="{empty(current-merge-key())}"
        types="{current-merge-key() ! (if (. instance of xs:untypedAtomic) then 'u' else if (. instance of
          xs:double) then 'd' else if (. instance of xs:integer) then 'i' else 'o')}"/>
    </xsl:merge-action>
  </xsl:merge>
</number>
<mixed>
  <xsl:merge>
    <xsl:merge-source name="y" select="doc('_merge-a.xml')/log/(h, e)">
      <xsl:merge-key select="@k/xs:integer(.)"/>
    </xsl:merge-source>
    <xsl:merge-source name="z" select="2, 3.0, 4e0">
      <xsl:merge-key select="."/>
    </xsl:merge-source>
    <xsl:merge-action>
      <g k="{current-merge-key()}" n="{count(current-merge-group())}" empty="{empty(current-merge-key())}"
        y="{count(current-merge-group('y'))}"/>
    </xsl:merge-action>
  </xsl:merge>
</mixed>
<constructor>
  <xsl:merge>
    <xsl:merge-source select="'b', 'a', 'c'" sort-before-merge="yes">
      <xsl:merge-key><xsl:value-of select="concat('k', .)"/></xsl:merge-key>
    </xsl:merge-source>
    <xsl:merge-source select="'ka', 'kc', 'kd'">
      <xsl:merge-key/>
    </xsl:merge-source>
    <xsl:merge-action>
      <g k="{current-merge-key()}" all="{current-merge-group()}"/>
    </xsl:merge-action>
  </xsl:merge>
</constructor>
<descending>
  <xsl:merge>
    <xsl:merge-source select="2, 1, 1, 3" sort-before-merge="yes">
      <xsl:merge-key select="." order="descending"/>
      <xsl:merge-key select="'x'"/>
    </xsl:merge-source>
    <xsl:merge-source select="5">
      <xsl:merge-key select="." order="descending"/>
      <xsl:merge-key select="'x'"/>
    </xsl:merge-source>
    <xsl:merge-action>
      <g k="{current-merge-key()}" all="{current-merge-group()}"/>
    </xsl:merge-action>
  </xsl:merge>
</descending>
</out>
</xsl:template>
</xsl:stylesheet>
